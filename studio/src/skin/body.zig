//! First-principles seamless manifold QuadMesh generator for the human/anime body:
//! 24-seg torso + clavicle/bust/waist/pelvis anatomy -> 2x16-seg legs + sculpted knees/calves/feet
//! -> 2x10-seg arms + 5-finger articulated hands -> 24-seg neck collar ready to weld 1:1 to head.zig.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const Vec3 = math.Vec3;
const CharSpec = spec.CharSpec;
const Region = spec.Region;
const Bone = spec.Bone;
const QuadMesh = qm.QuadMesh;
const Vertex = qm.Vertex;

pub const N_TORSO: usize = 24;
pub const N_LEG: usize = 16;
pub const N_ARM: usize = 10;

pub const BodyResult = struct {
    /// Top 24-vertex neck ring (k = 0..23, CCW from +Z -> +X -> -Z -> -X) to weld 1:1 with head.zig.
    neck_ring: [N_TORSO]u32,
};

fn smoothstep(e0: f32, e1: f32, x: f32) f32 {
    const t = std.math.clamp((x - e0) / (e1 - e0), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

fn gauss(x: f32, s: f32) f32 {
    const u = x / s;
    return @exp(-0.5 * u * u);
}

/// Spinal S-curve center offset in Z shared by torso rings and the gluteal field.
fn torsoZCenter(sp: CharSpec, row_y: f32) f32 {
    const neck_t = smoothstep(sp.y_clavicle, sp.y_chin, row_y);
    const neck_lordosis = (-0.004 * (1.0 - 0.45 * sp.stylize_anime)) * neck_t + 0.0045 * @sin(neck_t * std.math.pi);
    return sp.lumbar_curve * gauss(row_y - sp.y_waist, 0.09) -
        0.014 * gauss(row_y - sp.y_bust, 0.10) -
        0.006 * gauss(row_y - sp.y_hip_wide, 0.07) +
        neck_lordosis;
}

/// Buttocks as two rounded volumes, one per side, evaluated identically on torso rings AND upper-thigh rings,
/// so the lower pole and the gluteal fold continue across the leg branch seam; the cleft is the gap between them.
const Glute = struct {
    hk: f32,
    gx: f32,
    cy: f32,
    ry_lo: f32,
    ry_hi: f32,
    rx: f32,
    rz: f32,
    z_apex_k: f32,
    blend: f32,

    fn of(sp: CharSpec) Glute {
        const hk = sp.height / 1.629;
        // Apex sits low (under the hip joint, ~45% of crotch->hip-widest), long soft slope up into the lower back.
        const cy = sp.y_crotch + 0.45 * (sp.y_hip_wide - sp.y_crotch);
        const y_fold = sp.y_crotch - 0.034 * hk;
        const fem = 1.0 - sp.sex;
        return .{
            .hk = hk,
            .gx = sp.hip_x * 0.80,
            .cy = cy,
            .ry_lo = cy - y_fold,
            .ry_hi = (sp.y_iliac + 0.024 * hk) - cy,
            .rx = sp.hip_x * 1.10,
            .rz = 0.060 * hk,
            .z_apex_k = 1.04 + 0.06 * fem + 0.06 * fem * sp.stylize_anime,
            .blend = 0.016 * hk,
        };
    }

    /// Weight of the region whose back contour the lobes own (1 below the apex, 0 above the iliac crest).
    fn window(g: Glute, sp: CharSpec, y: f32) f32 {
        return 1.0 - smoothstep(g.cy, sp.y_iliac + 0.020 * g.hk, y);
    }

    /// Back-surface z of the nearer lobe at (x, y); outside the lobe it keeps receding so the field stays continuous.
    fn lobeZ(g: Glute, sp: CharSpec, x: f32, y: f32) f32 {
        const zc = torsoZCenter(sp, y) - sp.hip_rz_back * g.z_apex_k + g.rz;
        const dy = y - g.cy;
        const uy = dy / (if (dy < 0) g.ry_lo else g.ry_hi);
        const ux = (@abs(x) - g.gx) / g.rx;
        const uu = ux * ux + uy * uy;
        if (uu >= 1.0) return zc + g.rz * (uu - 1.0);
        return zc - g.rz * @sqrt(1.0 - uu);
    }

    /// Soft union of the body envelope with the lobes (only pushes backwards). Log-sum-exp is C-infinity, so the
    /// fold and the lobe rim never leave a curvature step for cel shading to turn into a line.
    fn apply(g: Glute, sp: CharSpec, x: f32, y: f32, z: f32) f32 {
        const zl = g.lobeZ(sp, x, y);
        const k = g.blend * 0.35;
        const a = -z;
        const b = -zl;
        const m = @max(a, b);
        return -(m + k * @log(@exp((a - m) / k) + @exp((b - m) / k)));
    }
};

/// Evaluates anatomical torso cross-section point at height `y` and azimuth `theta` (0 = +Z front, pi/2 = +X left).
fn torsoPoint(sp: CharSpec, row_y: f32, theta: f32) struct { p: Vec3, region: Region, b0: Bone, w0: f32, b1: Bone, w1: f32, outline: f32 } {
    const sx = @sin(theta);
    const cz = @cos(theta);
    const front = @max(0.0, cz);
    const back = @max(0.0, -cz);

    // Spinal S-curve center offset in Z (lumbar lordosis forward at waist, thoracic kyphosis back at upper chest,
    // physiological cervical lordosis centered around the true cervical column!)
    const z_center = torsoZCenter(sp, row_y);
    const glute = Glute.of(sp);

    // Piecewise smooth anatomical radii (rx, rz_front, rz_back) across vertical landmarks
    var rx: f32 = sp.waist_rx;
    var rzf: f32 = sp.waist_rz;
    var rzb: f32 = sp.waist_rz;

    if (row_y < sp.y_waist) {
        // Pelvis -> iliac -> waist: smooth continuous hip-to-waist S-contour (zero double-bump flank!)
        const t = smoothstep(sp.y_crotch, sp.y_waist, row_y);
        const hip_bell = gauss(row_y - (sp.y_hip_wide + 0.008), 0.095);
        const hip_flare: f32 = 0.011 * (1.0 - 0.50 * sp.stylize_anime) * (1.0 - 0.62 * sp.sex);
        const male_flank_smooth: f32 = 0.0055 * sp.sex * (1.0 - sp.stylize_anime) * gauss(row_y - (sp.y_iliac + 0.012), 0.075);
        rx = sp.waist_rx + (sp.hip_rx - sp.waist_rx) * std.math.pow(f32, 1.0 - t, 0.90) * 0.93 + hip_flare * hip_bell + male_flank_smooth;
        const y_belly = sp.y_hip_wide * 0.38 + sp.y_iliac * 0.62;
        const groin_pad = (0.0095 + 0.0055 * sp.sex) * (1.0 - 0.42 * sp.stylize_anime) * smoothstep(sp.y_iliac + 0.010, sp.y_crotch, row_y);
        rzf = sp.waist_rz + (sp.hip_rz_front - sp.waist_rz) * (1.0 - t) + groin_pad + 0.004 * (1.0 - 0.5 * sp.sex) * gauss(row_y - y_belly, 0.058);
        rzb = sp.waist_rz + (sp.hip_rz_back - sp.waist_rz) * (1.0 - t) * (0.80 - 0.24 * glute.window(sp, row_y) * gauss(sx, 0.30));
    } else if (row_y < sp.y_shoulder) {
        // Waist -> ribcage -> bust/pectoral -> broad level shoulder shelf
        const t = smoothstep(sp.y_waist, sp.y_shoulder, row_y);
        rx = sp.waist_rx + (sp.shoulder_x * 0.97 - sp.waist_rx) * std.math.pow(f32, t, 0.78);
        rx += 0.009 * gauss(row_y - sp.y_bust, 0.072);
        const pec_pad = 0.0130 * sp.sex * (1.0 - sp.stylize_anime) * gauss(row_y - (sp.y_bust - 0.008), 0.078);
        const back_pad = 0.0115 * sp.sex * (1.0 - sp.stylize_anime) * gauss(row_y - (sp.y_bust + 0.032), 0.082);
        rzf = sp.waist_rz + (sp.chest_rz - sp.waist_rz) * smoothstep(sp.y_waist, sp.y_bust, row_y) * (1.0 - 0.14 * smoothstep(sp.y_bust + 0.03, sp.y_shoulder, row_y)) + pec_pad;
        rzb = sp.waist_rz + (sp.chest_rz * 1.00 - sp.waist_rz) * smoothstep(sp.y_waist, sp.y_axilla, row_y) * (1.0 - 0.12 * smoothstep(sp.y_axilla, sp.y_shoulder, row_y)) + back_pad;
    } else if (row_y < sp.y_clavicle + 0.005) {
        // Broad smooth shoulder dome clearing clavicle S-curve, acromion roof & upper trapezius (ZERO spikes!)
        const y_roof = sp.y_clavicle + 0.005;
        const t = smoothstep(sp.y_shoulder, y_roof, row_y);
        const sh_rx = sp.shoulder_x * 0.97;
        const clav_rx = sp.shoulder_x * (0.91 - 0.03 * sp.stylize_anime);
        rx = sh_rx + (clav_rx - sh_rx) * t;
        const sh_rzf = sp.chest_rz * 0.84 + 0.008 * sp.sex * (1.0 - sp.stylize_anime);
        const clav_rzf = sp.chest_rz * (0.75 - 0.03 * sp.stylize_anime) + 0.007 * sp.sex * (1.0 - sp.stylize_anime);
        const sh_rzb = sp.chest_rz * 0.87 + 0.008 * sp.sex * (1.0 - sp.stylize_anime);
        const clav_rzb = sp.chest_rz * (0.79 - 0.03 * sp.stylize_anime) + 0.008 * sp.sex * (1.0 - sp.stylize_anime);
        rzf = sh_rzf + (clav_rzf - sh_rzf) * t;
        rzb = sh_rzb + (clav_rzb - sh_rzb) * t;
    } else if (row_y < sp.y_neck_base + 0.008) {
        // C2-SMOOTH CONCAVE TRAPEZIUS-TO-NECK COLLAR (`y_clavicle + 0.005` -> `y_neck_base + 0.008`):
        // Sweeps gracefully upward and inward over upper trapezius & clavicle with generous clearance (ZERO jagged spikes!)
        const y_roof = sp.y_clavicle + 0.005;
        const y_col_top = sp.y_neck_base + 0.008;
        const t = smoothstep(y_roof, y_col_top, row_y);
        const clav_rx = sp.shoulder_x * (0.91 - 0.03 * sp.stylize_anime);
        const neck_base_rx = sp.neck_rx * (1.16 - 0.06 * sp.stylize_anime);
        const p_lat: f32 = 1.50 + 0.22 * sp.stylize_anime;
        rx = neck_base_rx + (clav_rx - neck_base_rx) * std.math.pow(f32, 1.0 - t, p_lat);
        const clav_rzf = sp.chest_rz * (0.75 - 0.03 * sp.stylize_anime) + 0.007 * sp.sex * (1.0 - sp.stylize_anime);
        const clav_rzb = sp.chest_rz * (0.79 - 0.03 * sp.stylize_anime) + 0.008 * sp.sex * (1.0 - sp.stylize_anime);
        const neck_base_rz = sp.neck_rz * (1.15 - 0.03 * sp.stylize_anime);
        rzf = neck_base_rz * 1.00 + (clav_rzf - neck_base_rz * 1.00) * std.math.pow(f32, 1.0 - t, 1.30 + 0.22 * sp.stylize_anime);
        rzb = neck_base_rz * 1.15 + (clav_rzb - neck_base_rz * 1.15) * std.math.pow(f32, 1.0 - t, 1.25 + 0.22 * sp.stylize_anime);
    } else {
        // DISTINCT VERTICAL CYLINDRICAL HUMAN NECK (`y_neck_base + 0.008` -> `y_chin - 0.011`):
        // Clean vertical column seated smoothly outside cervical muscles with gentle collar fillet at base!
        const tn = smoothstep(sp.y_neck_base + 0.008, sp.y_chin - 0.011, row_y);
        const base_flare = (0.12 - 0.07 * sp.stylize_anime) * std.math.pow(f32, 1.0 - tn, 2.0);
        const mid_waist = @sin(tn * std.math.pi);
        rx = sp.neck_rx * (1.06 + base_flare - 0.025 * mid_waist);
        rzf = sp.neck_rz * (1.03 + base_flare * 0.45 - 0.015 * mid_waist);
        rzb = sp.neck_rz * (1.16 + base_flare * 0.45 + 0.03 * tn);
    }

    // Superellipse-like cross-section: torso is wider/flatter front-and-back, softer at hips/neck
    const flat_k: f32 = 0.08 * (1.0 - smoothstep(sp.y_clavicle, sp.y_neck_base + 0.022, row_y));
    var x = sx * rx * (1.0 + flat_k * sx * sx);
    var z = z_center + (if (cz >= 0) cz * rzf else cz * rzb);

    // --- Fine First-Principles Anatomical Surface Sculpting ---
    // 0) Dual anterolateral hip-to-thigh root envelope (prevents sartorius / rectus femoris / TFL groin poke-through!)
    if (row_y < sp.y_waist) {
        const groin_vert = smoothstep(sp.y_waist - 0.015, sp.y_crotch + 0.010, row_y);
        const thigh_arc_lat = gauss(@abs(x) - sp.hip_x * 0.88, 0.054);
        const groin_front_fill = (0.0125 + 0.0065 * sp.sex) * (1.0 - 0.48 * sp.stylize_anime) * groin_vert * thigh_arc_lat * smoothstep(0.15, 0.78, front);
        z += groin_front_fill;
    }

    // 1) Feminine bust teardrop volume (natural upper slope from clavicle, fuller lower pole, soft sternum valley)
    const bust_dy = row_y - (sp.y_bust - sp.bust_drop);
    const bust_vert = if (bust_dy > 0)
        gauss(bust_dy, 0.064) // smooth upper pectoral slope!
    else
        gauss(bust_dy, 0.036); // defined inframammary curve!
    const bust_lat = gauss(@abs(x) - sp.bust_sep_x, 0.039);
    const bust_mask = bust_vert * bust_lat * smoothstep(0.15, 0.65, front);
    z += sp.bust_protrusion * bust_mask;
    x += (if (x >= 0) @as(f32, 1) else -1) * 0.005 * bust_mask;

    // 2) Sternum valley & subtle abdominal linea alba
    const midline = gauss(x, 0.018);
    z -= 0.005 * midline * front * gauss(row_y - sp.y_bust, 0.045);
    z -= 0.0025 * midline * front * gauss(row_y - (sp.y_waist - 0.03), 0.055);

    // 3) Clavicle ridge + ultra-soft suprasternal notch dip (zero sharp V-pinch!)
    const clav_y = sp.y_clavicle - 0.008 * smoothstep(0.02, 0.12, @abs(x));
    const clav_band = gauss(row_y - clav_y, 0.015) * smoothstep(0.020, 0.048, @abs(x)) * (1.0 - smoothstep(0.11, 0.16, @abs(x)));
    z += sp.clavicle_prominence * (0.72 + 0.28 * (1.0 - sp.stylize_anime)) * clav_band * smoothstep(0.25, 0.80, front);
    // Gentle organic suprasternal dip (never a sharp crease or triangular pinch on front/profile!)
    z -= 0.0014 * (1.0 - 0.55 * sp.stylize_anime) * gauss(x, 0.024) * gauss(row_y - (sp.y_clavicle + 0.006), 0.020) * front;

    // 4) Restrained Sternocleidomastoid hint on neck (silky smooth on anime, subtle sculpted relief on realistic)
    const scm_x = 0.014 + 0.024 * smoothstep(sp.y_neck_base, sp.y_chin, row_y);
    const scm = gauss(@abs(x) - scm_x, 0.013) * smoothstep(sp.y_neck_base - 0.005, sp.y_neck_base + 0.024, row_y) * (1.0 - smoothstep(sp.y_chin - 0.01, sp.y_chin + 0.01, row_y));
    z += 0.0014 * (1.0 - 0.50 * sp.stylize_anime) * scm * smoothstep(0.15, 0.82, front);

    // 5) Posterior spinal furrow (erector spinae groove) & gluteal cleft / double-curve
    const spine_groove = gauss(x, 0.020) * back * smoothstep(sp.y_hip_wide - 0.04, sp.y_waist, row_y) * (1.0 - smoothstep(sp.y_axilla, sp.y_neck_base, row_y));
    z += 0.0095 * spine_groove; // pushes inward (+Z) along back midline!
    // Gluteal lobes (shared with the upper-thigh rings in `buildLeg`)
    if (back > 0.0) z = glute.apply(sp, x, row_y, z);

    // 6) Scapula & upper-back fullness (clears scapular spine & infraspinatus on athletic male & female!)
    const scap = gauss(@abs(x) - 0.068, 0.044) * gauss(row_y - (sp.y_bust + 0.036), 0.058) * back;
    z -= (0.0095 + 0.0045 * sp.sex * (1.0 - sp.stylize_anime)) * scap;

    // Material zoning (stylized anime anatomical blocking vs pure study)
    var region: Region = .body_skin;
    if (sp.style_mode == .anime_base) {
        // Sarashi ivory chest wrap (underbust to upper bust, leaving collarbone, shoulders, and neck 100% bare!)
        if (row_y >= sp.y_waist + 0.015 and row_y <= sp.y_bust + 0.038) {
            region = .cloth_sec;
        } else if (row_y >= sp.y_hip_wide - 0.025 and row_y < sp.y_waist + 0.015) {
            // Crimson waist sash & short hakama/skirt base
            region = if (row_y > sp.y_iliac + 0.025) .cloth_drk else .cloth_pri;
        } else if (row_y < sp.y_hip_wide - 0.025) {
            region = .cloth_sec; // inner shorts hem
        }
    } else if (sp.style_mode == .anatomy_study) {
        if (row_y >= sp.y_crotch and row_y <= sp.y_bust + 0.035) region = .cloth_drk;
    }

    // Smooth anatomical spine bone blending
    var b0: Bone = .pelvis;
    var b1: Bone = .pelvis;
    var w0: f32 = 1.0;
    var w1: f32 = 0.0;
    if (row_y < sp.y_waist) {
        const t = smoothstep(sp.y_hip_joint, sp.y_waist, row_y);
        b0 = .pelvis;
        b1 = .spine_low;
        w0 = 1 - t;
        w1 = t;
    } else if (row_y < sp.y_underbust) {
        const t = smoothstep(sp.y_waist, sp.y_underbust, row_y);
        b0 = .spine_low;
        b1 = .spine_mid;
        w0 = 1 - t;
        w1 = t;
    } else if (row_y < sp.y_axilla) {
        const t = smoothstep(sp.y_underbust, sp.y_axilla, row_y);
        b0 = .spine_mid;
        b1 = .chest;
        w0 = 1 - t;
        w1 = t;
    } else if (row_y < sp.y_neck_base + 0.008) {
        // Lateral shoulder/clavicle roof binds smoothly to clavicle, while central collar blends chest->neck!
        const lat_sh = smoothstep(sp.neck_rx * 1.15, sp.shoulder_x * 0.72, @abs(x));
        if (lat_sh > 0.15) {
            const b_cl: Bone = if (x >= 0.0) .clavicle_l else .clavicle_r;
            const t_sh = smoothstep(sp.y_axilla, sp.y_shoulder, row_y);
            b0 = .chest;
            b1 = b_cl;
            w1 = t_sh * lat_sh * 0.82;
            w0 = 1.0 - w1;
        } else {
            const t = smoothstep(sp.y_clavicle, sp.y_neck_base + 0.008, row_y);
            b0 = .chest;
            b1 = .neck;
            w0 = 1.0 - t;
            w1 = t;
        }
    } else {
        const t = smoothstep(sp.y_neck_base + 0.008, sp.y_chin, row_y);
        b0 = .neck;
        b1 = .head;
        w0 = 1.0 - t;
        w1 = t;
    }

    // Strictly monotonic ANSUR II thoracic-inlet, trapezius canopy & nuchal lift:
    //   Smoothly arches over clavicle lateral-superior border, acromion & upper trapezius (ZERO clavicle/trap spikes!),
    //   then tapers gently toward `y_chin - 0.011` so `neck_ring` stays strictly below `head.zig` `rings[0..2]`!
    const side = @abs(sx);
    const up_inlet = smoothstep(sp.y_axilla + 0.012, sp.y_clavicle + 0.006, row_y);
    const neck_taper = 1.0 - 0.45 * smoothstep(sp.y_clavicle + 0.012, sp.y_chin - 0.011, row_y);
    const post_amp = 0.023 * (1.0 - 0.45 * sp.stylize_anime) + 0.006 * sp.sex;
    // Gentle anterolateral clavicle/trapezius roof clearance across mid-collar (eliminates vertical spike pops on anime & realistic!)
    const clav_canopy = (0.0110 + 0.0045 * (1.0 - sp.stylize_anime)) *
        gauss(row_y - (sp.y_clavicle + 0.006), 0.016) *
        smoothstep(0.08, 0.65, side) *
        (1.0 - smoothstep(sp.shoulder_x * 0.80, sp.shoulder_x * 1.05, @abs(x)));
    const post_lift = post_amp * up_inlet * neck_taper *
        smoothstep(-0.22, 0.85, back + 0.48 * side) *
        (1.0 - smoothstep(sp.shoulder_x * 0.62, sp.shoulder_x * 0.98, @abs(x))) +
        clav_canopy -
        0.0010 * front * smoothstep(sp.y_neck_base + 0.008, sp.y_chin - 0.011, row_y);
    const y_out = row_y + post_lift;

    // Modulate outline width on concave anterolateral neck & supraclavicular valleys so inverted-hull backfaces
    // NEVER bleed through front/3-4 skin as jagged squiggles, while keeping crisp 90-deg throat & outer silhouettes!
    var outline: f32 = 0.0022;
    if (row_y > sp.y_clavicle - 0.012) {
        const prof_mid = gauss(sx, 0.16) * front;
        const ant_groove = smoothstep(-0.06, 0.38, cz) * (1.0 - prof_mid) * smoothstep(sp.y_clavicle - 0.012, sp.y_clavicle + 0.008, row_y);
        const base_neck_w: f32 = if (row_y > sp.y_neck_base)
            (0.00145 * (1.0 - prof_mid) + 0.00078 * prof_mid)
        else
            (0.00180 * (1.0 - prof_mid) + 0.00085 * prof_mid);
        outline = base_neck_w * (1.0 - ant_groove) + 0.00015 * ant_groove;
    }
    return .{ .p = Vec3.init(x, y_out, z), .region = region, .b0 = b0, .w0 = w0, .b1 = b1, .w1 = w1, .outline = outline };
}

/// Builds one sculpted 16-vert leg, offset malleoli, teardrop heel, high medial arch & 5 articulated pure-quad toes!
fn buildLeg(mesh: *QuadMesh, sp: CharSpec, root_ring: [N_LEG]u32, side: f32) !void {
    const b_thigh: Bone = if (side > 0) .thigh_l else .thigh_r;
    const b_shin: Bone = if (side > 0) .shin_l else .shin_r;
    const b_foot: Bone = if (side > 0) .foot_l else .foot_r;

    // 100% ANSUR II landmark-proportional lower limb geometry across ANY stature!
    const hk = sp.height / 1.629;
    const fl = sp.foot_len;
    const z_an: f32 = -0.010; // exact match to `spec.joints()[foot_l/r].z` and `bone_leg.zig` `f_frame`!
    const y_shin_top = sp.y_knee - 0.034 * hk;
    const y_ank = sp.y_ankle;
    const shin_span = @max(y_shin_top - y_ank, 0.18 * hk);
    const glute = Glute.of(sp);

    const Station = struct {
        y: f32,
        cx: f32,
        cz: f32,
        rx: f32,
        rzf: f32,
        rzb: f32,
        knee_k: f32 = 0,
        vmo_k: f32 = 0,
        lat_calf: f32 = 0, // lateral gastrocnemius head: peaks higher (~70% shin height) with long sleek outer sweep!
        med_calf: f32 = 0, // medial gastrocnemius head: peaks lower (~58% shin height) with fuller inner curve!
        shin_s: f32 = 0, // S-curved subcutaneous tibial crest + anterolateral tibialis anterior fullness
        ach_k: f32 = 0, // narrow posterior Achilles cord + deep bilateral retromalleolar hollows!
        med_mal: f32 = 0, // high anterior medial malleolus peak (`y_ankle + 0.013*hk`)
        lat_mal: f32 = 0, // low posterior lateral malleolus peak (`y_ankle - 0.010*hk`)
    };

    const stations = [_]Station{
        // Thigh -> Suprapatellar VMO taper -> Smooth Sculpted Knee
        // Thigh root: lower glute pole -> gluteal fold (back contour comes from `Glute`, shared with the torso rings)
        .{ .y = sp.y_crotch - 0.008 * hk, .cx = side * (sp.hip_x * 1.04), .cz = 0.001, .rx = sp.thigh_rx * 1.14, .rzf = sp.thigh_rz * 1.13, .rzb = sp.thigh_rz * 1.14 },
        .{ .y = sp.y_crotch - 0.030 * hk, .cx = side * (sp.hip_x * 1.03), .cz = 0.002, .rx = sp.thigh_rx * 1.10, .rzf = sp.thigh_rz * 1.10, .rzb = sp.thigh_rz * 1.12 },
        .{ .y = sp.y_crotch - 0.056 * hk, .cx = side * (sp.hip_x * 1.02), .cz = 0.003, .rx = sp.thigh_rx * 1.06, .rzf = sp.thigh_rz * 1.07, .rzb = sp.thigh_rz * 1.08 },
        .{ .y = sp.y_crotch * 0.67 + sp.y_knee * 0.33, .cx = side * (sp.hip_x * 1.01), .cz = 0.005, .rx = sp.thigh_rx * 1.00, .rzf = sp.thigh_rz * 1.02, .rzb = sp.thigh_rz * 1.02 },
        .{ .y = sp.y_crotch * 0.36 + sp.y_knee * 0.64, .cx = side * (sp.hip_x * 0.95), .cz = 0.007, .rx = sp.thigh_rx * 0.84, .rzf = sp.thigh_rz * 0.87, .rzb = sp.thigh_rz * 0.85, .vmo_k = 0.35 },
        .{ .y = sp.y_knee + 0.054 * hk, .cx = side * (sp.hip_x * 0.912), .cz = 0.009, .rx = sp.knee_r * 1.08, .rzf = sp.knee_r * 1.07, .rzb = sp.knee_r * 1.03, .knee_k = 0.30, .vmo_k = 0.85 },
        .{ .y = sp.y_knee + 0.020 * hk, .cx = side * (sp.hip_x * 0.902), .cz = 0.009, .rx = sp.knee_r * 1.00, .rzf = sp.knee_r * 1.06, .rzb = sp.knee_r * 0.98, .knee_k = 0.82, .vmo_k = 0.42 },
        .{ .y = sp.y_knee - 0.004 * hk, .cx = side * (sp.hip_x * 0.896), .cz = 0.008, .rx = sp.knee_r * 0.97, .rzf = sp.knee_r * 1.05, .rzb = sp.knee_r * 0.94, .knee_k = 1.0, .vmo_k = 0.15 },
        .{ .y = y_shin_top, .cx = side * (sp.hip_x * 0.892), .cz = 0.002, .rx = sp.knee_r * 0.96, .rzf = sp.knee_r * 0.95, .rzb = sp.knee_r * 0.96, .knee_k = 0.30, .lat_calf = 0.32, .med_calf = 0.24, .shin_s = 0.25 },
        // Asymmetric Gastrocnemius -> Concave Supramalleolar Achilles Bow -> Protruding Rounded Calcaneal Heel!
        .{ .y = y_ank + shin_span * 0.85, .cx = side * (sp.hip_x * 0.892), .cz = -0.003, .rx = sp.calf_rx * 0.94, .rzf = sp.calf_rz * 0.93, .rzb = sp.calf_rz * 1.04, .lat_calf = 0.78, .med_calf = 0.56, .shin_s = 0.55 },
        .{ .y = y_ank + shin_span * 0.71, .cx = side * (sp.hip_x * 0.890), .cz = -0.005, .rx = sp.calf_rx * 1.02, .rzf = sp.calf_rz * 0.94, .rzb = sp.calf_rz * 1.08, .lat_calf = 1.00, .med_calf = 0.88, .shin_s = 0.85 },
        .{ .y = y_ank + shin_span * 0.58, .cx = side * (sp.hip_x * 0.884), .cz = -0.007, .rx = sp.calf_rx * 1.01, .rzf = sp.calf_rz * 0.91, .rzb = sp.calf_rz * 1.06, .lat_calf = 0.80, .med_calf = 1.00, .shin_s = 1.00 },
        .{ .y = y_ank + shin_span * 0.44, .cx = side * (sp.hip_x * 0.876), .cz = -0.006, .rx = sp.calf_rx * 0.85, .rzf = sp.calf_rz * 0.88, .rzb = sp.calf_rz * 0.88, .lat_calf = 0.46, .med_calf = 0.54, .shin_s = 0.82, .ach_k = 0.22 },
        .{ .y = y_ank + shin_span * 0.30, .cx = side * (sp.hip_x * 0.868), .cz = z_an + 0.004 * hk, .rx = sp.calf_rx * 0.69, .rzf = @max(sp.calf_rz * 0.80, 0.172 * fl), .rzb = 0.178 * fl, .lat_calf = 0.18, .med_calf = 0.16, .shin_s = 0.50, .ach_k = 0.56 },
        // Smooth Supramalleolar Retinaculum & Tibialis Anterior clearance (`rzf = 0.174*fl`, ZERO anterior shin spikes!)
        .{ .y = y_ank + 0.056 * hk, .cx = side * (sp.hip_x * 0.862), .cz = z_an + 0.003 * hk, .rx = sp.ankle_rx * 1.08, .rzf = 0.174 * fl, .rzb = 0.168 * fl, .shin_s = 0.18, .ach_k = 0.80 },
        .{ .y = y_ank + 0.022 * hk, .cx = side * (sp.hip_x * 0.860), .cz = z_an + 0.002 * hk, .rx = sp.ankle_rx * 1.00, .rzf = 0.168 * fl, .rzb = 0.162 * fl, .shin_s = 0.04, .ach_k = 1.00, .med_mal = 0.44 },
        .{ .y = y_ank + 0.004 * hk, .cx = side * (sp.hip_x * 0.858), .cz = z_an, .rx = sp.ankle_rx * 0.98, .rzf = 0.166 * fl, .rzb = 0.176 * fl, .ach_k = 0.94, .med_mal = 0.98, .lat_mal = 0.38 },
        .{ .y = y_ank - 0.011 * hk, .cx = side * (sp.hip_x * 0.861), .cz = z_an, .rx = sp.ankle_rx * 0.98, .rzf = 0.172 * fl, .rzb = 0.204 * fl, .ach_k = 0.66, .med_mal = 0.18, .lat_mal = 0.96 },
    };

    var prev = root_ring;
    for (stations) |st| {
        var cur: [N_LEG]u32 = undefined;
        for (0..N_LEG) |k| {
            const fk: f32 = @floatFromInt(k);
            const raw_ang = if (side > 0)
                (fk - 0.8) * (std.math.tau / @as(f32, N_LEG))
            else
                (fk + 0.8) * (std.math.tau / @as(f32, N_LEG));

            const sx = @sin(raw_ang);
            const cz = @cos(raw_ang);
            const outer = @max(0.0, sx * side); // +1 lateral
            const inner = @max(0.0, -sx * side); // +1 medial
            const front = @max(0.0, cz);
            const back = @max(0.0, -cz);

            var lx = sx * st.rx;
            var lz = if (cz >= 0) cz * st.rzf else cz * st.rzb;

            // 1) Suprapatellar medial VMO teardrop + sculpted patella facet & parapatellar/popliteal hollows
            if (st.vmo_k > 0.01) {
                lx -= side * 0.0032 * hk * st.vmo_k * inner * (0.45 + 0.55 * front);
                lz += 0.0028 * hk * st.vmo_k * inner * front;
            }
            if (st.knee_k > 0.01) {
                lz += 0.0052 * hk * st.knee_k * gauss(sx, 0.34) * front;
                lz -= 0.0022 * hk * st.knee_k * gauss(@abs(sx) - 0.56, 0.18) * front; // parapatellar dimples
                lz += 0.0046 * hk * st.knee_k * gauss(sx, 0.42) * back; // popliteal hollow flanked by hamstring cords
            }
            // 2) Asymmetric Gastrocnemius (high lateral sweep vs fuller lower medial curve + subtle inter-head valley)
            if (st.lat_calf > 0.01 or st.med_calf > 0.01) {
                lx += side * 0.0062 * hk * st.lat_calf * outer * (0.35 + 0.65 * back);
                lx -= side * 0.0060 * hk * st.med_calf * inner * (0.35 + 0.65 * back);
                lz -= 0.0035 * hk * @max(st.lat_calf, st.med_calf) * gauss(@abs(sx) - 0.36, 0.28) * back;
                lz += 0.0016 * hk * @min(st.lat_calf, st.med_calf) * gauss(sx, 0.14) * back; // inter-gastrocnemius midline hint
            }
            // 3) S-curved anterior tibial crest + anterolateral tibialis anterior muscle plane
            if (st.shin_s > 0.01) {
                const crest_sx = -side * 0.08;
                lz += 0.0032 * hk * st.shin_s * gauss(sx - crest_sx, 0.22) * front;
                lz += 0.0024 * hk * st.shin_s * gauss(sx * side - 0.42, 0.26) * front; // TA fullness lateral to crest
            }
            // 4) Narrow taut Achilles cord + deep medial & lateral retromalleolar hollows (`para-Achilles sulci`)!
            if (st.ach_k > 0.01) {
                // Carve retromalleolar hollows deeply on both sides of the narrow posterior Achilles ridge
                const retro_hol = gauss(@abs(sx) - 0.56, 0.24) * smoothstep(0.05, 0.78, back);
                lz += (0.0105 * fl) * st.ach_k * retro_hol;
                lx *= (1.0 - 0.09 * st.ach_k * retro_hol);
                // Crisp narrow central Achilles tendon ridge
                lz -= (0.012 * fl) * st.ach_k * gauss(sx, 0.20) * back;
            }
            // 5) Offset Malleoli: High anterior-medial malleolus vs Low posterior-lateral malleolus!
            if (st.med_mal > 0.01) {
                const mm_w = inner * gauss(cz - 0.10, 0.50);
                lx -= side * (0.0062 * hk) * st.med_mal * mm_w;
                lz += (0.0016 * hk) * st.med_mal * mm_w;
            }
            if (st.lat_mal > 0.01) {
                const lm_w = outer * gauss(cz + 0.14, 0.50);
                lx += side * (0.0060 * hk) * st.lat_mal * lm_w;
                lz -= (0.0018 * hk) * st.lat_mal * lm_w;
            }

            if (lz < 0.0) lz = glute.apply(sp, st.cx + lx, st.y, st.cz + lz) - st.cz;

            const uv_v = 0.17 + 0.83 * std.math.clamp((st.y - (y_ank - 0.012 * hk)) / @max(sp.y_crotch - y_ank, 0.3), 0.0, 1.0);
            const knee_blush = 0.34 * st.knee_k * gauss(sx, 0.42) * front;
            var v: Vertex = .{
                .pos = Vec3.init(st.cx + lx, st.y, st.cz + lz),
                .uv = .{ 0.5 + 0.5 * sx * side, uv_v },
                .outline_w = 0.0019,
                .spec = 0.45,
                .extra = knee_blush,
            };
            if (st.y > sp.y_knee + 0.05) {
                const t = smoothstep(sp.y_crotch, sp.y_crotch - 0.08, st.y);
                qm.setBone2(&v, .pelvis, 1.0 - t, b_thigh, t);
            } else if (st.y > sp.y_knee - 0.05) {
                const t = smoothstep(sp.y_knee + 0.05, sp.y_knee - 0.05, st.y);
                qm.setBone2(&v, b_thigh, 1.0 - t, b_shin, t);
            } else if (st.y > y_ank + 0.040 * hk) {
                qm.setBone1(&v, b_shin);
            } else {
                const t = smoothstep(y_ank + 0.040 * hk, y_ank - 0.010 * hk, st.y);
                qm.setBone2(&v, b_shin, 1.0 - t, b_foot, t);
            }
            cur[k] = try mesh.addVert(v);
        }
        try mesh.bridgeClosed(&cur, &prev, .body_skin);
        prev = cur;
    }

    // --- L-Shaped Anatomical Human Foot: Plump Teardrop Heel -> Carved-In Medial Arch -> MTP Ball -> 5 Pure-Quad Toes ---
    const foot_cx = side * (sp.hip_x * 0.86);
    const flat_s = 1.0 - 0.08 * sp.stylize_anime;
    const foot_reg: Region = .body_skin;

    // Explicit monotonic Dorsal `(top_y, top_z)` + Plantar/Heel `(bot_y, bot_z)` L-bend stations:
    // Guarantees 100% fold-free anterior ankle flexure (`top_y` strictly down, `top_z` strictly forward)
    // AND a lush spherical/teardrop posterior calcaneal heel pad turning smoothly into the high medial arch!
    const FootStation = struct {
        top_y: f32,
        top_z: f32,
        bot_y: f32,
        bot_z: f32,
        rx_in: f32,
        rx_out: f32,
        z_in_shift: f32,
        z_out_shift: f32,
        arch_lift: f32,
        arch_tuck: f32,
        flat_sole: f32,
        shin_w: f32,
        uv_v: f32,
        heel_blush: f32,
    };

    const foot_stations = [_]FootStation{
        // F0: Sub-malleolar neck & upper rounded posterior calcaneal dome (`bot_z = -0.238*fl`, compact egg heel!)
        .{
            .top_y = 0.0525 * hk,
            .top_z = z_an + 0.172 * fl,
            .bot_y = 0.0365 * hk,
            .bot_z = z_an - 0.238 * fl,
            .rx_in = 0.124 * fl,
            .rx_out = 0.124 * fl,
            .z_in_shift = 0.0,
            .z_out_shift = -0.005 * fl,
            .arch_lift = 0.0,
            .arch_tuck = 0.0,
            .flat_sole = 0.04,
            .shin_w = 0.22,
            .uv_v = 0.156,
            .heel_blush = 0.28,
        },
        // F1: Plump Spherical/Egg-Shaped Calcaneal Heel Apex (`bot_z = -0.252*fl`, compact sculpted heel bulb!)
        .{
            .top_y = 0.0480 * hk * flat_s,
            .top_z = z_an + 0.204 * fl,
            .bot_y = 0.0210 * hk,
            .bot_z = z_an - 0.252 * fl,
            .rx_in = 0.128 * fl,
            .rx_out = 0.128 * fl,
            .z_in_shift = 0.003 * fl,
            .z_out_shift = -0.006 * fl,
            .arch_lift = 0.0,
            .arch_tuck = 0.0,
            .flat_sole = 0.14,
            .shin_w = 0.0,
            .uv_v = 0.145,
            .heel_blush = 0.50,
        },
        // F1B: Smooth circular posterior-inferior heel turn (`bot_y = 0.0055*hk`, zero corner!)
        .{
            .top_y = 0.0442 * hk * flat_s,
            .top_z = z_an + 0.232 * fl,
            .bot_y = 0.0055 * hk,
            .bot_z = z_an - 0.222 * fl,
            .rx_in = 0.132 * fl,
            .rx_out = 0.134 * fl,
            .z_in_shift = 0.004 * fl,
            .z_out_shift = -0.008 * fl,
            .arch_lift = 0.0,
            .arch_tuck = 0.0,
            .flat_sole = 0.30,
            .shin_w = 0.0,
            .uv_v = 0.136,
            .heel_blush = 0.48,
        },
        // F2: Grounded rounded plantar heel pad (`bot_y = 0.0005`) + graceful dorsal instep dome!
        .{
            .top_y = 0.0408 * hk * flat_s,
            .top_z = z_an + 0.264 * fl,
            .bot_y = 0.0005,
            .bot_z = z_an - 0.154 * fl,
            .rx_in = 0.138 * fl,
            .rx_out = 0.140 * fl,
            .z_in_shift = 0.006 * fl,
            .z_out_shift = -0.010 * fl,
            .arch_lift = 0.0042 * hk,
            .arch_tuck = 0.008 * fl,
            .flat_sole = 0.50,
            .shin_w = 0.0,
            .uv_v = 0.127,
            .heel_blush = 0.40,
        },
        // F2B: Anterior Rim of Spherical Calcaneal Heel Pad rising into Lateral Bridge & High Medial Arch!
        .{
            .top_y = 0.0372 * hk * flat_s,
            .top_z = z_an + 0.304 * fl,
            .bot_y = 0.0022 * hk,
            .bot_z = z_an + 0.018 * fl,
            .rx_in = 0.146 * fl,
            .rx_out = 0.148 * fl,
            .z_in_shift = 0.009 * fl,
            .z_out_shift = -0.014 * fl,
            .arch_lift = 0.0168 * hk,
            .arch_tuck = 0.023 * fl,
            .flat_sole = 0.68,
            .shin_w = 0.0,
            .uv_v = 0.116,
            .heel_blush = 0.10,
        },
        // F3: High Carved-In Medial Longitudinal Arch Peak & Subtle Lateral Calcaneocuboid Arch!
        .{
            .top_y = 0.0332 * hk * flat_s,
            .top_z = z_an + 0.358 * fl,
            .bot_y = 0.0032 * hk,
            .bot_z = z_an + 0.200 * fl,
            .rx_in = 0.152 * fl,
            .rx_out = 0.154 * fl,
            .z_in_shift = 0.014 * fl,
            .z_out_shift = -0.018 * fl,
            .arch_lift = 0.0205 * hk,
            .arch_tuck = 0.029 * fl,
            .flat_sole = 0.80,
            .shin_w = 0.0,
            .uv_v = 0.104,
            .heel_blush = 0.04,
        },
        // F4: Distal Metatarsal Shafts (arch sweeping down toward wide forefoot ball)
        .{
            .top_y = 0.0282 * hk * flat_s,
            .top_z = z_an + 0.440 * fl,
            .bot_y = 0.0012 * hk,
            .bot_z = z_an + 0.374 * fl,
            .rx_in = 0.158 * fl,
            .rx_out = 0.156 * fl,
            .z_in_shift = 0.024 * fl,
            .z_out_shift = -0.030 * fl,
            .arch_lift = 0.0074 * hk,
            .arch_tuck = 0.010 * fl,
            .flat_sole = 0.90,
            .shin_w = 0.0,
            .uv_v = 0.090,
            .heel_blush = 0.16,
        },
        // F5: Weight-Bearing Forefoot Metatarsal Ball Pad (extends to base of proximal phalanges, cf. Ref 2!)
        .{
            .top_y = 0.0234 * hk * flat_s,
            .top_z = z_an + 0.528 * fl,
            .bot_y = 0.0005,
            .bot_z = z_an + 0.516 * fl,
            .rx_in = 0.158 * fl,
            .rx_out = 0.155 * fl,
            .z_in_shift = 0.042 * fl,
            .z_out_shift = -0.052 * fl,
            .arch_lift = 0.0,
            .arch_tuck = 0.0,
            .flat_sole = 1.0,
            .shin_w = 0.0,
            .uv_v = 0.074,
            .heel_blush = 0.44,
        },
    };

    for (foot_stations) |fs| {
        const cy = 0.5 * (fs.top_y + fs.bot_y);
        const cz = 0.5 * (fs.top_z + fs.bot_z);
        const dy = 0.5 * (fs.top_y - fs.bot_y);
        const dz = 0.5 * (fs.top_z - fs.bot_z);
        var cur: [N_LEG]u32 = undefined;
        for (0..N_LEG) |k| {
            const fk: f32 = @floatFromInt(k);
            const raw_ang = if (side > 0) (fk - 0.8) * (std.math.tau / @as(f32, N_LEG)) else (fk + 0.8) * (std.math.tau / @as(f32, N_LEG));
            const sx = @sin(raw_ang);
            const cz_a = @cos(raw_ang);
            const outer = @max(0.0, sx * side);
            const inner = @max(0.0, -sx * side);
            const plant = @max(0.0, -cz_a);
            const deep_plant = smoothstep(0.48, 0.95, plant);

            const lat_rx = if (sx * side >= 0.0) fs.rx_out else fs.rx_in;
            // Carve plantar arch inward strictly on the underside (`deep_plant`) so medial wall stays silk-smooth over navicular!
            const x = foot_cx + sx * lat_rx + side * fs.arch_tuck * inner * deep_plant;
            const u_t = if (cz_a >= 0.0)
                cz_a
            else
                -(plant * (1.0 - fs.flat_sole) + std.math.pow(f32, plant, 0.56) * fs.flat_sole);

            var y = cy + u_t * dy;
            const z = cz + u_t * dz + fs.z_in_shift * inner + fs.z_out_shift * outer;

            if (cz_a < 0.0) {
                y = @max(y, 0.0005) + fs.arch_lift * std.math.pow(f32, inner, 0.85) * plant;
            } else {
                y = @max(y, 0.002);
                y += 0.0028 * hk * inner * cz_a;
            }

            var v: Vertex = .{
                .pos = Vec3.init(x, y, z),
                .uv = .{ 0.5 + 0.5 * sx * side, fs.uv_v },
                .outline_w = 0.0016,
                .spec = 0.36,
                .extra = fs.heel_blush * plant * (1.0 - 0.75 * inner * smoothstep(0.004 * hk, 0.012 * hk, fs.arch_lift)),
            };
            if (fs.shin_w > 0.01 and cz_a > 0.0) {
                const sw = fs.shin_w * cz_a;
                qm.setBone2(&v, b_shin, sw, b_foot, 1.0 - sw);
            } else {
                qm.setBone1(&v, b_foot);
            }
            cur[k] = try mesh.addVert(v);
        }
        try mesh.bridgeClosed(&cur, &prev, foot_reg);
        prev = cur;
    }

    // --- F6: Exact 16-Vert -> 4x6 Grid (`G[0..3][0..5]`) -> 5 Compact Articulated Pure-Quad Sculpted Toes! ---
    // True anatomical interdigital skin web sits ~halfway along the proximal phalanges (`0.61*fl -> 0.47*fl`),
    // giving natural compact 25-30mm free toes nestled snugly together (never long splayed finger-toes!)
    const u_med_lat = [6]f32{ -0.154 * fl, -0.065 * fl, -0.009 * fl, 0.047 * fl, 0.100 * fl, 0.152 * fl };
    const z_med_lat = [6]f32{ 0.578 * fl, 0.614 * fl, 0.596 * fl, 0.558 * fl, 0.514 * fl, 0.470 * fl };
    const y_bot_ml = [6]f32{ 0.0018 * hk, 0.0032 * hk, 0.0032 * hk, 0.0032 * hk, 0.0030 * hk, 0.0020 * hk };
    const y_top_ml = [6]f32{ 0.0222 * hk, 0.0206 * hk, 0.0194 * hk, 0.0182 * hk, 0.0172 * hk, 0.0162 * hk };
    const row_t = [4]f32{ 0.0, 0.34, 0.68, 1.0 };

    var g_pos: [4][6]Vec3 = undefined;
    var g_uv_u: [6]f32 = undefined;
    for (0..6) |c| {
        const mi: usize = if (side > 0) c else 5 - c; // 0 = medial Hallux border, 5 = lateral Pinky border
        g_uv_u[c] = @as(f32, @floatFromInt(mi)) / 5.0;
        for (0..4) |r| {
            const tr = row_t[r];
            const mid_bulge = @sin(tr * std.math.pi);
            var x_loc = u_med_lat[mi];
            if (mi == 0) x_loc -= 0.0040 * fl * mid_bulge;
            if (mi == 5) x_loc += 0.0035 * fl * mid_bulge;
            var z_loc = z_med_lat[mi];
            if (mi >= 1 and mi <= 4) z_loc += 0.0065 * fl * mid_bulge;
            const y_loc = y_bot_ml[mi] * (1.0 - tr) + y_top_ml[mi] * tr;
            g_pos[r][c] = Vec3.init(foot_cx + side * x_loc, y_loc, z_an + z_loc);
        }
    }

    const makeMtpVert = struct {
        fn add(m: *QuadMesh, pos: Vec3, u: f32, r_idx: usize, bf: Bone) !u32 {
            var v: Vertex = .{
                .pos = pos,
                .uv = .{ u, 0.058 },
                .outline_w = 0.0013,
                .spec = 0.36,
                .extra = if (r_idx == 0) 0.32 else 0.0,
            };
            qm.setBone1(&v, bf);
            return m.addVert(v);
        }
    }.add;

    var G: [4][6]u32 = undefined;
    var cur_mtp: [N_LEG]u32 = undefined;
    if (side > 0) {
        // Left foot (`side = +1`): exact phase match to `prev[0..15]`!
        cur_mtp[0] = try makeMtpVert(mesh, g_pos[3][1], g_uv_u[1], 3, b_foot);
        cur_mtp[1] = try makeMtpVert(mesh, g_pos[3][2], g_uv_u[2], 3, b_foot);
        cur_mtp[2] = try makeMtpVert(mesh, g_pos[3][3], g_uv_u[3], 3, b_foot);
        cur_mtp[3] = try makeMtpVert(mesh, g_pos[3][4], g_uv_u[4], 3, b_foot);
        cur_mtp[4] = try makeMtpVert(mesh, g_pos[3][5], g_uv_u[5], 3, b_foot);
        cur_mtp[5] = try makeMtpVert(mesh, g_pos[2][5], g_uv_u[5], 2, b_foot);
        cur_mtp[6] = try makeMtpVert(mesh, g_pos[1][5], g_uv_u[5], 1, b_foot);
        cur_mtp[7] = try makeMtpVert(mesh, g_pos[0][5], g_uv_u[5], 0, b_foot);
        cur_mtp[8] = try makeMtpVert(mesh, g_pos[0][4], g_uv_u[4], 0, b_foot);
        cur_mtp[9] = try makeMtpVert(mesh, g_pos[0][3], g_uv_u[3], 0, b_foot);
        cur_mtp[10] = try makeMtpVert(mesh, g_pos[0][2], g_uv_u[2], 0, b_foot);
        cur_mtp[11] = try makeMtpVert(mesh, g_pos[0][1], g_uv_u[1], 0, b_foot);
        cur_mtp[12] = try makeMtpVert(mesh, g_pos[0][0], g_uv_u[0], 0, b_foot);
        cur_mtp[13] = try makeMtpVert(mesh, g_pos[1][0], g_uv_u[0], 1, b_foot);
        cur_mtp[14] = try makeMtpVert(mesh, g_pos[2][0], g_uv_u[0], 2, b_foot);
        cur_mtp[15] = try makeMtpVert(mesh, g_pos[3][0], g_uv_u[0], 3, b_foot);

        G[0] = .{ cur_mtp[12], cur_mtp[11], cur_mtp[10], cur_mtp[9], cur_mtp[8], cur_mtp[7] };
        G[3] = .{ cur_mtp[15], cur_mtp[0], cur_mtp[1], cur_mtp[2], cur_mtp[3], cur_mtp[4] };
        G[1][0] = cur_mtp[13];
        G[2][0] = cur_mtp[14];
        G[1][5] = cur_mtp[6];
        G[2][5] = cur_mtp[5];
    } else {
        // Right foot (`side = -1`): exact mirror-symmetric phase match to `prev[0..15]`!
        cur_mtp[0] = try makeMtpVert(mesh, g_pos[3][4], g_uv_u[4], 3, b_foot);
        cur_mtp[1] = try makeMtpVert(mesh, g_pos[3][5], g_uv_u[5], 3, b_foot);
        cur_mtp[2] = try makeMtpVert(mesh, g_pos[2][5], g_uv_u[5], 2, b_foot);
        cur_mtp[3] = try makeMtpVert(mesh, g_pos[1][5], g_uv_u[5], 1, b_foot);
        cur_mtp[4] = try makeMtpVert(mesh, g_pos[0][5], g_uv_u[5], 0, b_foot);
        cur_mtp[5] = try makeMtpVert(mesh, g_pos[0][4], g_uv_u[4], 0, b_foot);
        cur_mtp[6] = try makeMtpVert(mesh, g_pos[0][3], g_uv_u[3], 0, b_foot);
        cur_mtp[7] = try makeMtpVert(mesh, g_pos[0][2], g_uv_u[2], 0, b_foot);
        cur_mtp[8] = try makeMtpVert(mesh, g_pos[0][1], g_uv_u[1], 0, b_foot);
        cur_mtp[9] = try makeMtpVert(mesh, g_pos[0][0], g_uv_u[0], 0, b_foot);
        cur_mtp[10] = try makeMtpVert(mesh, g_pos[1][0], g_uv_u[0], 1, b_foot);
        cur_mtp[11] = try makeMtpVert(mesh, g_pos[2][0], g_uv_u[0], 2, b_foot);
        cur_mtp[12] = try makeMtpVert(mesh, g_pos[3][0], g_uv_u[0], 3, b_foot);
        cur_mtp[13] = try makeMtpVert(mesh, g_pos[3][1], g_uv_u[1], 3, b_foot);
        cur_mtp[14] = try makeMtpVert(mesh, g_pos[3][2], g_uv_u[2], 3, b_foot);
        cur_mtp[15] = try makeMtpVert(mesh, g_pos[3][3], g_uv_u[3], 3, b_foot);

        G[0] = .{ cur_mtp[9], cur_mtp[8], cur_mtp[7], cur_mtp[6], cur_mtp[5], cur_mtp[4] };
        G[3] = .{ cur_mtp[12], cur_mtp[13], cur_mtp[14], cur_mtp[15], cur_mtp[0], cur_mtp[1] };
        G[1][0] = cur_mtp[10];
        G[2][0] = cur_mtp[11];
        G[1][5] = cur_mtp[3];
        G[2][5] = cur_mtp[2];
    }

    try mesh.bridgeClosed(&cur_mtp, &prev, foot_reg);

    // Populate the 8 interior interdigital web saddle vertices `G[1..2][1..4]` (valence-4 web saddles!)
    for (1..3) |r| {
        for (1..5) |c| {
            G[r][c] = try makeMtpVert(mesh, g_pos[r][c], g_uv_u[c], r, b_foot);
        }
    }

    // Extrude all 5 compact, strictly non-overlapping 8-vert squircle toes (`digit = 0` Hallux -> `digit = 4` Pinky)!
    const ToeSpec = struct { x0: f32, x1: f32, z0: f32, z1: f32, hw: f32, y_top0: f32, y_top1: f32 };
    const toe_specs = [5]ToeSpec{
        // Digit 0 (Hallux): ~1.65x wider, flattened dorsal nail bed, plump rounded plantar pulp!
        .{ .x0 = -0.109 * fl, .x1 = -0.103 * fl, .z0 = 0.614 * fl, .z1 = 0.736 * fl, .hw = 0.0422 * fl, .y_top0 = 0.0222 * hk, .y_top1 = 0.0190 * hk },
        // Digit 1 (Toe 2): compact & nestled smoothly beside Hallux (zero cage overlap!)
        .{ .x0 = -0.037 * fl, .x1 = -0.037 * fl, .z0 = 0.614 * fl, .z1 = 0.730 * fl, .hw = 0.0266 * fl, .y_top0 = 0.0194 * hk, .y_top1 = 0.0158 * hk },
        // Digit 2 (Toe 3): smooth oblique cascade
        .{ .x0 = 0.019 * fl, .x1 = 0.017 * fl, .z0 = 0.588 * fl, .z1 = 0.692 * fl, .hw = 0.0258 * fl, .y_top0 = 0.0184 * hk, .y_top1 = 0.0150 * hk },
        // Digit 3 (Toe 4): compact ring toe
        .{ .x0 = 0.074 * fl, .x1 = 0.068 * fl, .z0 = 0.548 * fl, .z1 = 0.638 * fl, .hw = 0.0248 * fl, .y_top0 = 0.0174 * hk, .y_top1 = 0.0142 * hk },
        // Digit 4 (Toe 5 / Pinky): cute, compact & gently tucked inward toward Toe 4!
        .{ .x0 = 0.126 * fl, .x1 = 0.113 * fl, .z0 = 0.496 * fl, .z1 = 0.570 * fl, .hw = 0.0238 * fl, .y_top0 = 0.0164 * hk, .y_top1 = 0.0134 * hk },
    };

    // Squircle-octagon profile preserves full toe fullness under Catmull-Clark without adjacent cage overlap!
    const oct_x = [8]f32{ -0.74, 0.74, 1.00, 0.98, 0.72, -0.72, -0.98, -1.00 };
    const oct_y = [8]f32{ -0.96, -0.96, -0.38, 0.38, 0.96, 0.96, 0.38, -0.38 };
    const toe_steps = [5]struct { frac: f32, w_mul: f32, y_bot_hallux: f32, y_bot_lesser: f32, nail_flat: f32, pulp_blush: f32 }{
        .{ .frac = 0.00, .w_mul = 0.97, .y_bot_hallux = 0.0016, .y_bot_lesser = 0.0028, .nail_flat = 0.00, .pulp_blush = 0.22 },
        .{ .frac = 0.28, .w_mul = 0.95, .y_bot_hallux = 0.0020, .y_bot_lesser = 0.0034, .nail_flat = 0.00, .pulp_blush = 0.16 },
        .{ .frac = 0.56, .w_mul = 0.92, .y_bot_hallux = 0.0018, .y_bot_lesser = 0.0030, .nail_flat = 0.15, .pulp_blush = 0.24 },
        .{ .frac = 0.82, .w_mul = 0.98, .y_bot_hallux = 0.0008, .y_bot_lesser = 0.0010, .nail_flat = 1.00, .pulp_blush = 0.46 },
        .{ .frac = 1.00, .w_mul = 0.72, .y_bot_hallux = 0.0036, .y_bot_lesser = 0.0032, .nail_flat = 0.35, .pulp_blush = 0.42 },
    };

    for (0..5) |col| {
        const digit: usize = if (side > 0) col else 4 - col;
        const ts = toe_specs[digit];
        const uv_toe_u = (@as(f32, @floatFromInt(digit)) + 0.5) / 5.0;

        var ring_prev = [8]u32{
            G[0][col],     G[0][col + 1], G[1][col + 1], G[2][col + 1],
            G[3][col + 1], G[3][col],     G[2][col],     G[1][col],
        };

        for (toe_steps) |st_t| {
            const f = st_t.frac;
            const xc = foot_cx + side * (ts.x0 * (1.0 - f) + ts.x1 * f);
            const zc = z_an + (ts.z0 * (1.0 - f) + ts.z1 * f);
            const y_bot = (if (digit == 0) st_t.y_bot_hallux else st_t.y_bot_lesser) * hk;
            var y_top = ts.y_top0 * (1.0 - f) + ts.y_top1 * f;
            if (f > 0.92) y_top = (if (digit == 0) @as(f32, 0.0148) else 0.0118) * hk;
            const y_mid = 0.5 * (y_bot + y_top);
            const hy = 0.5 * (y_top - y_bot);
            const hw = ts.hw * st_t.w_mul;

            var ring_cur: [8]u32 = undefined;
            for (0..8) |m| {
                var px = xc + oct_x[m] * hw;
                // Subtle lateral border rounding on 5th toe (`digit == 4`)
                if (digit == 4 and oct_x[m] * side > 0.2) {
                    px -= side * 0.0018 * fl * f;
                }
                var py = y_mid + oct_y[m] * hy;
                // Subtle flat dorsal nail-bed plane at distal phalanx (`m = 4, 5`)!
                if ((m == 4 or m == 5) and st_t.nail_flat > 0.01) {
                    py -= (if (digit == 0) @as(f32, 0.0011) else 0.0007) * hk * st_t.nail_flat;
                }
                py = @max(py, 0.0005);
                const is_pulp = oct_y[m] < -0.2;
                const is_nail = (m == 4 or m == 5) and st_t.nail_flat > 0.4;
                var v: Vertex = .{
                    .pos = Vec3.init(px, py, zc),
                    .uv = .{ uv_toe_u, 0.048 * (1.0 - f) + 0.004 },
                    .outline_w = 0.0011,
                    .spec = if (is_nail) 0.72 else 0.36,
                    .extra = if (is_pulp) st_t.pulp_blush else if (is_nail) 0.26 else 0.06,
                };
                qm.setBone1(&v, b_foot);
                ring_cur[m] = try mesh.addVert(v);
            }
            try mesh.bridgeClosed(&ring_prev, &ring_cur, foot_reg);
            ring_prev = ring_cur;
        }

        // Close the 8-vert distal toe tip with 3 pure outward (+Z) quads — 0 triangles, 0 poles > 5!
        _ = try mesh.addQuad(.{ .v = .{ ring_prev[0], ring_prev[1], ring_prev[2], ring_prev[7] }, .region = foot_reg });
        _ = try mesh.addQuad(.{ .v = .{ ring_prev[7], ring_prev[2], ring_prev[3], ring_prev[6] }, .region = foot_reg });
        _ = try mesh.addQuad(.{ .v = .{ ring_prev[6], ring_prev[3], ring_prev[4], ring_prev[5] }, .region = foot_reg });
    }
}

/// Builds one sculpted 10-vert arm -> 10->14 manifold wrist-palm expansion ->
/// 8-vert articulated anatomical thumb (from 2x2 radial thenar socket) +
/// 4x5 knuckle grid -> four 8-vert squircle-octagon fingers 1:1 aligned to the 27-bone hand!
fn buildArm(mesh: *QuadMesh, sp: CharSpec, socket: [N_ARM]u32, side: f32) !void {
    const js = sp.joints();
    const b_clav: Bone = if (side > 0) .clavicle_l else .clavicle_r;
    const b_uarm: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
    const b_farm: Bone = if (side > 0) .forearm_l else .forearm_r;
    const b_hand: Bone = if (side > 0) .hand_l else .hand_r;

    const p_sh = js[@intFromEnum(b_uarm)];
    const p_el = js[@intFromEnum(b_farm)];
    const p_wr = js[@intFromEnum(b_hand)];

    const dir_u = p_el.sub(p_sh).norm();
    const dir_f = p_wr.sub(p_el).norm();
    const fwd = Vec3.init(0, 0, 1);

    // Exact match to `bones/arm.zig` hand coordinate frame & stature scaling!
    const hk = sp.height / 1.629;
    const h_dist = dir_f.add(Vec3.init(side * 0.14, -0.05, 0.08)).norm();
    const h_dors = fwd.cross(h_dist).mul(side).norm(); // outward dorsal normal (+v_up for both arms!)
    const h_rad = h_dist.cross(h_dors).mul(side).norm(); // radial/thumb side (+Z anterior for both arms!)
    // u_ortho = h_dors x h_dist: -h_rad on left (+X), +h_rad on right (-X) -> matches socket ring_uv!
    const h_u_ortho = h_dors.cross(h_dist).norm();

    const hsl = (sp.hand_len * (0.82 - 0.20 * sp.stylize_anime)) / 0.177;
    const hw = hsl * (0.82 - 0.18 * sp.stylize_anime + 0.08 * sp.sex);
    const hrob = 1.0 + 0.12 * (1.0 - sp.stylize_anime);
    const curl_k = 1.0 - 0.84 * sp.stylize_anime;
    const br = hk * (1.0 + 0.12 * sp.sex) * (1.0 - 0.10 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);

    const ring_uv = [N_ARM][2]f32{
        .{ -0.72, -0.68 }, // 0
        .{ -0.26, -0.96 }, // 1
        .{ 0.26, -0.96 },  // 2
        .{ 0.72, -0.68 },  // 3
        .{ 1.00, 0.00 },   // 4
        .{ 0.72, 0.68 },   // 5
        .{ 0.26, 0.96 },   // 6
        .{ -0.26, 0.96 },  // 7
        .{ -0.72, 0.68 },  // 8
        .{ -1.00, 0.00 },  // 9
    };

    const ArmStation = struct { pos: Vec3, dir: Vec3, ru: f32, rv: f32, b0: Bone, w0: f32, b1: Bone, w1: f32, reg: Region };
    const u_mid = p_sh.add(p_el.sub(p_sh).mul(0.50));
    const f_up = p_el.add(p_wr.sub(p_el).mul(0.32));
    const f_mid = p_el.add(p_wr.sub(p_el).mul(0.68));

    const glove_reg: Region = if (sp.style_mode == .anime_base and side > 0) .cloth_drk else .body_skin;
    const wrap_reg: Region = if (sp.style_mode == .anime_base and side > 0) .cloth_sec else .body_skin;

    const arm_k = (sp.height / 1.56) * (0.94 + 0.16 * sp.sex) * (0.86 + 0.14 * sp.muscle_mass) * (1.0 - 0.14 * sp.stylize_anime);
    const delt_boost = 1.0 + 0.12 * sp.sex * (1.0 - sp.stylize_anime);
    // Wrist clearance strictly encloses radial/ulnar styloids (`br`) AND carpal arch (`hw`) across ALL presets (male/female/anime)!
    const wr_ru = @max(@max(0.0230 * arm_k, 0.0255 * hw * hrob + 0.0040 * hk), 0.0255 * br + 0.0048 * hk);
    const wr_rv = @max(@max(0.0182 * arm_k, 0.0175 * hw * hrob + 0.0038 * hk), 0.0185 * br + 0.0044 * hk);
    const stations = [_]ArmStation{
        // Deltoid cap (smooth athletic shoulder transition into armhole roof!)
        .{ .pos = p_sh.add(dir_u.mul(0.024 * arm_k)), .dir = dir_u, .ru = 0.047 * arm_k * delt_boost, .rv = 0.052 * arm_k * delt_boost, .b0 = b_clav, .w0 = 0.35, .b1 = b_uarm, .w1 = 0.65, .reg = .body_skin },
        // Upper biceps / deltoid insertion
        .{ .pos = p_sh.add(dir_u.mul(0.080 * arm_k)), .dir = dir_u, .ru = 0.037 * arm_k, .rv = 0.039 * arm_k, .b0 = b_uarm, .w0 = 1.0, .b1 = b_uarm, .w1 = 0.0, .reg = .body_skin },
        // Mid upper arm
        .{ .pos = u_mid, .dir = dir_u, .ru = 0.034 * arm_k, .rv = 0.036 * arm_k, .b0 = b_uarm, .w0 = 1.0, .b1 = b_uarm, .w1 = 0.0, .reg = .body_skin },
        // Above elbow
        .{ .pos = p_el.sub(dir_u.mul(0.040 * arm_k)), .dir = dir_u.add(dir_f).norm(), .ru = 0.031 * arm_k, .rv = 0.032 * arm_k, .b0 = b_uarm, .w0 = 0.8, .b1 = b_farm, .w1 = 0.2, .reg = .body_skin },
        // Elbow joint
        .{ .pos = p_el, .dir = dir_u.add(dir_f).norm(), .ru = 0.030 * arm_k, .rv = 0.031 * arm_k, .b0 = b_uarm, .w0 = 0.5, .b1 = b_farm, .w1 = 0.5, .reg = .body_skin },
        // Upper forearm (brachioradialis fullness)
        .{ .pos = f_up, .dir = dir_f, .ru = 0.033 * arm_k, .rv = 0.031 * arm_k, .b0 = b_farm, .w0 = 1.0, .b1 = b_farm, .w1 = 0.0, .reg = .body_skin },
        // Mid forearm taper
        .{ .pos = f_mid, .dir = dir_f, .ru = 0.026 * arm_k, .rv = 0.024 * arm_k, .b0 = b_farm, .w0 = 1.0, .b1 = b_farm, .w1 = 0.0, .reg = wrap_reg },
        // Proximal wrist joint (clears radial & ulnar styloids + retinacula cleanly!)
        .{ .pos = p_wr.sub(h_dist.mul(0.005 * hk)), .dir = h_dist, .ru = wr_ru, .rv = wr_rv, .b0 = b_farm, .w0 = 0.45, .b1 = b_hand, .w1 = 0.55, .reg = wrap_reg },
    };

    var prev = socket;
    for (stations) |st| {
        const u_ax = if (side > 0) fwd.mul(-1.0) else fwd;
        const v_ax = st.dir.cross(u_ax).norm();
        const v_up = if (v_ax.y < 0) v_ax.mul(-1) else v_ax;
        const u_ortho = v_up.cross(st.dir).norm();

        var cur: [N_ARM]u32 = undefined;
        for (0..N_ARM) |k| {
            const p = st.pos.add(u_ortho.mul(ring_uv[k][0] * st.ru)).add(v_up.mul(ring_uv[k][1] * st.rv));
            var v: Vertex = .{
                .pos = p,
                .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, N_ARM), 0.5 },
                .outline_w = 0.0016,
                .spec = 0.42,
            };
            qm.setBone2(&v, st.b0, st.w0, st.b1, st.w1);
            cur[k] = try mesh.addVert(v);
        }
        try mesh.bridgeClosed(&prev, &cur, st.reg);
        prev = cur;
    }

    // Helper for hand-space coordinates: origin at p_wr, +cr = radial (thumb), +cd = dorsal, +cl = distal
    const handPt = struct {
        fn eval(origin: Vec3, ax_r: Vec3, ax_d: Vec3, ax_l: Vec3, cr: f32, cd: f32, cl: f32) Vec3 {
            return origin.add(ax_r.mul(cr)).add(ax_d.mul(cd)).add(ax_l.mul(cl));
        }
    }.eval;
    const makeHandVert = struct {
        fn add(m: *QuadMesh, pos: Vec3, u: f32, v_coord: f32, ow: f32, spec_v: f32, extra_v: f32, b_fa: Bone, fa_w: f32, b_hd: Bone) !u32 {
            var vert: Vertex = .{
                .pos = pos,
                .uv = .{ u, v_coord },
                .outline_w = ow,
                .spec = spec_v,
                .extra = extra_v,
            };
            if (fa_w > 0.01) {
                qm.setBone2(&vert, b_fa, fa_w, b_hd, 1.0 - fa_w);
            } else {
                qm.setBone1(&vert, b_hd);
            }
            return m.addVert(vert);
        }
    }.add;

    // --- 14-Vertex Sculpted Anatomical Palm (4 Rings: Carpal -> Mid-Thenar -> Web/Distal-Palm -> 4x5 Knuckle Grid!) ---
    // Ring layout k = 0..13 maps 1:1 to H[0..3][0..4] perimeter:
    //   Palmar (bottom): 0..4 (-u -> +u)
    //   +u border:       5, 6 (palmar -> dorsal)
    //   Dorsal (top):    7..11 (+u -> -u)
    //   -u border:       12, 13 (dorsal -> palmar)
    // On left hand (side > 0): -u = radial (thumb/index), +u = ulnar (pinky).
    // On right hand (side < 0): -u = ulnar (pinky), +u = radial (thumb/index).
    const N_PALM: usize = 14;
    const palm_uv14 = [N_PALM][2]f32{
        .{ -0.88, -0.92 }, // 0: bot -u corner
        .{ -0.44, -0.98 }, // 1: bot -mid
        .{ 0.00, -1.00 },  // 2: bot center
        .{ 0.44, -0.98 },  // 3: bot +mid
        .{ 0.88, -0.92 },  // 4: bot +u corner
        .{ 1.00, -0.34 },  // 5: +u lower mid
        .{ 1.00, 0.34 },   // 6: +u upper mid
        .{ 0.88, 0.92 },   // 7: top +u corner
        .{ 0.44, 0.98 },   // 8: top +mid
        .{ 0.00, 1.00 },   // 9: top center
        .{ -0.44, 0.98 },  // 10: top -mid
        .{ -0.88, 0.92 },  // 11: top -u corner
        .{ -1.00, 0.34 },  // 12: -u upper mid
        .{ -1.00, -0.34 }, // 13: -u lower mid
    };

    const skin_pad: f32 = 0.0024 * hk + 0.0014 * (1.0 - sp.stylize_anime) * hk;
    const PalmStation = struct {
        cl: f32,
        r_rad: f32,
        r_uln: f32,
        d_top: f32,
        d_bot: f32,
        thenar_bulge: f32,
        hypo_bulge: f32,
        dors_arch: f32,
        palm_cup: f32,
        fa_w: f32,
    };
    const palm_stations = [3]PalmStation{
        // P0: Distal carpal row / wrist heel (clears pisiform, hook of hamate, scaphoid, trapezium & retinacula!)
        .{
            .cl = 0.015 * hsl,
            .r_rad = 0.0265 * hw * hrob + skin_pad,
            .r_uln = 0.0245 * hw * hrob + skin_pad,
            .d_top = 0.0135 * hw * hrob + skin_pad,
            .d_bot = 0.0165 * hw * hrob + skin_pad,
            .thenar_bulge = 0.0042 * hw * hrob,
            .hypo_bulge = 0.0032 * hw * hrob,
            .dors_arch = 0.0018 * hw,
            .palm_cup = 0.0005 * hw,
            .fa_w = 0.16,
        },
        // P1: Mid-palm (full plump thenar eminence + hypothenar pad + transverse metacarpal dorsal arch!)
        .{
            .cl = 0.042 * hsl,
            .r_rad = 0.0335 * hw * hrob + skin_pad,
            .r_uln = 0.0305 * hw * hrob + skin_pad,
            .d_top = 0.0132 * hw * hrob + skin_pad,
            .d_bot = 0.0165 * hw * hrob + skin_pad,
            .thenar_bulge = 0.0092 * hw * hrob,
            .hypo_bulge = 0.0054 * hw * hrob,
            .dors_arch = 0.0028 * hw,
            .palm_cup = 0.0016 * hw,
            .fa_w = 0.0,
        },
        // P2: Distal metacarpal shafts / first web saddle (sweeps smoothly into knuckle line & thumb MCP web!)
        .{
            .cl = 0.066 * hsl,
            .r_rad = 0.0315 * hw * hrob + skin_pad,
            .r_uln = 0.0305 * hw * hrob + skin_pad,
            .d_top = 0.0128 * hw * hrob + skin_pad,
            .d_bot = 0.0158 * hw * hrob + skin_pad,
            .thenar_bulge = 0.0068 * hw * hrob,
            .hypo_bulge = 0.0046 * hw * hrob,
            .dors_arch = 0.0026 * hw,
            .palm_cup = 0.0008 * hw,
            .fa_w = 0.0,
        },
    };

    var palm_rings: [4][N_PALM]u32 = undefined;
    for (0..3) |ri| {
        const ps = palm_stations[ri];
        for (0..N_PALM) |k| {
            // Skip the single interior vertex of the 2x2 radial thumb socket (zero orphan vertices!)
            if (ri == 1 and ((side > 0 and k == 13) or (side < 0 and k == 5))) {
                palm_rings[ri][k] = 0;
                continue;
            }
            const u = palm_uv14[k][0]; // -1..-u_ortho, +1..+u_ortho
            const v_loc = palm_uv14[k][1]; // -1..palmar, +1..dorsal
            // Convert u to radial coordinate: +1 = radial (thumb), -1 = ulnar (pinky)
            const rad_s = -side * u;
            const cr = if (rad_s >= 0.0) rad_s * ps.r_rad else rad_s * ps.r_uln;
            var cd = if (v_loc >= 0.0) v_loc * ps.d_top else v_loc * ps.d_bot;

            // Sculpted anatomical hand planes (Thenar, Hypothenar, Dorsal Transverse Arch, Gentle Palm Cup)
            const is_palm = @max(0.0, -v_loc);
            const is_dors = @max(0.0, v_loc);
            cd -= ps.thenar_bulge * is_palm * smoothstep(0.05, 0.88, rad_s);
            cd -= ps.hypo_bulge * is_palm * smoothstep(0.18, 0.92, -rad_s);
            cd += ps.palm_cup * is_palm * gauss(rad_s - 0.04, 0.34);
            cd += ps.dors_arch * is_dors * gauss(rad_s - 0.10, 0.58);

            // Subtle oblique distal knuckle taper on ulnar side (MC5 is shorter than MC2/MC3!)
            const cl_oblique = ps.cl - 0.0055 * hsl * @as(f32, @floatFromInt(ri)) * smoothstep(0.25, 1.0, -rad_s);
            // Gently flair thumb-socket rim vertices outward toward 1st metacarpal & thenar eminence
            var cr_out = cr;
            var cd_out = cd;
            if ((side > 0 and (k == 0 or k == 12 or k == 13)) or (side < 0 and (k == 4 or k == 5 or k == 6))) {
                if (ri == 1 or ri == 2) {
                    cr_out += 0.0038 * hw * hrob;
                    if (v_loc < 0.0) cd_out -= 0.0032 * hw * hrob;
                }
            }

            const pos = handPt(p_wr, h_rad, h_dors, h_dist, cr_out, cd_out, cl_oblique);
            palm_rings[ri][k] = try makeHandVert(
                mesh,
                pos,
                @as(f32, @floatFromInt(k)) / @as(f32, N_PALM),
                0.30 + 0.06 * @as(f32, @floatFromInt(ri)),
                0.0014,
                0.40,
                0.0,
                b_farm,
                ps.fa_w,
                b_hand,
            );
        }
    }

    // --- Seamless Pure-Quad 10 -> 14 Manifold Expansion (`prev[0..9]` -> `palm_rings[0][0..13]`) ---
    // Two mirror-symmetric 1-to-3 quad splits (+2 verts each -> 10 + 4 = 14) with 0 triangles & 0 non-manifold edges!
    const addSplit1To3 = struct {
        fn run(
            m: *QuadMesh,
            a: u32,
            b: u32,
            a_out: u32,
            m1: u32,
            m2: u32,
            b_out: u32,
            reg: Region,
            b_fa: Bone,
            b_hd: Bone,
        ) !void {
            const pa = m.verts.items[a].pos;
            const pb = m.verts.items[b].pos;
            const pm1 = m.verts.items[m1].pos;
            const pm2 = m.verts.items[m2].pos;
            const p_pos = pa.mul(0.38).add(pm1.mul(0.46)).add(pb.mul(0.08)).add(pm2.mul(0.08));
            const q_pos = pb.mul(0.38).add(pm2.mul(0.46)).add(pa.mul(0.08)).add(pm1.mul(0.08));
            var vp: Vertex = .{ .pos = p_pos, .uv = .{ 0.5, 0.28 }, .outline_w = 0.0014, .spec = 0.40 };
            var vq: Vertex = .{ .pos = q_pos, .uv = .{ 0.5, 0.28 }, .outline_w = 0.0014, .spec = 0.40 };
            qm.setBone2(&vp, b_fa, 0.30, b_hd, 0.70);
            qm.setBone2(&vq, b_fa, 0.30, b_hd, 0.70);
            const pid = try m.addVert(vp);
            const qid = try m.addVert(vq);
            _ = try m.addQuad(.{ .v = .{ a, b, qid, pid }, .region = reg });
            _ = try m.addQuad(.{ .v = .{ a, pid, m1, a_out }, .region = reg });
            _ = try m.addQuad(.{ .v = .{ pid, qid, m2, m1 }, .region = reg });
            _ = try m.addQuad(.{ .v = .{ qid, b, b_out, m2 }, .region = reg });
        }
    }.run;

    const r14_0 = palm_rings[0];
    if (side > 0) {
        // Left hand: split 3->4 (ulnar palmar corner) & 8->9 (radial dorsal corner)
        _ = try mesh.addQuad(.{ .v = .{ prev[0], prev[1], r14_0[1], r14_0[0] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[1], prev[2], r14_0[2], r14_0[1] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[2], prev[3], r14_0[3], r14_0[2] }, .region = glove_reg });
        try addSplit1To3(mesh, prev[3], prev[4], r14_0[3], r14_0[4], r14_0[5], r14_0[6], glove_reg, b_farm, b_hand);
        _ = try mesh.addQuad(.{ .v = .{ prev[4], prev[5], r14_0[7], r14_0[6] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[5], prev[6], r14_0[8], r14_0[7] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[6], prev[7], r14_0[9], r14_0[8] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[7], prev[8], r14_0[10], r14_0[9] }, .region = glove_reg });
        try addSplit1To3(mesh, prev[8], prev[9], r14_0[10], r14_0[11], r14_0[12], r14_0[13], glove_reg, b_farm, b_hand);
        _ = try mesh.addQuad(.{ .v = .{ prev[9], prev[0], r14_0[0], r14_0[13] }, .region = glove_reg });
    } else {
        // Right hand: exact mirror — split 4->5 (radial dorsal corner) & 9->0 (ulnar palmar corner)
        _ = try mesh.addQuad(.{ .v = .{ prev[0], prev[1], r14_0[2], r14_0[1] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[1], prev[2], r14_0[3], r14_0[2] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[2], prev[3], r14_0[4], r14_0[3] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[3], prev[4], r14_0[5], r14_0[4] }, .region = glove_reg });
        try addSplit1To3(mesh, prev[4], prev[5], r14_0[5], r14_0[6], r14_0[7], r14_0[8], glove_reg, b_farm, b_hand);
        _ = try mesh.addQuad(.{ .v = .{ prev[5], prev[6], r14_0[9], r14_0[8] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[6], prev[7], r14_0[10], r14_0[9] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[7], prev[8], r14_0[11], r14_0[10] }, .region = glove_reg });
        _ = try mesh.addQuad(.{ .v = .{ prev[8], prev[9], r14_0[12], r14_0[11] }, .region = glove_reg });
        try addSplit1To3(mesh, prev[9], prev[0], r14_0[12], r14_0[13], r14_0[0], r14_0[1], glove_reg, b_farm, b_hand);
    }

    // --- Ring 3 (`palm_rings[3]`): Exact 4x5 Knuckle-Web Grid (`H[0..3][0..4]`) aligned 1:1 to MC2..MC5 Heads! ---
    // Columns mi = 0..4 run strictly radial (Index outer) -> ulnar (Pinky outer)
    const u_rad_uln = [5]f32{
        0.0278 * hw * hrob + skin_pad,
        0.0112 * hw,
        -0.0024 * hw,
        -0.0149 * hw,
        -(0.0285 * hw * hrob + skin_pad),
    };
    // Anatomical oblique knuckle & interdigital web line (web sits slightly distal to MC head!)
    const l_rad_uln = [5]f32{ 0.0848 * hsl, 0.0915 * hsl, 0.0912 * hsl, 0.0846 * hsl, 0.0756 * hsl };
    const d_top_ru = [5]f32{
        0.0124 * hw * hrob + skin_pad,
        0.0146 * hw * hrob + skin_pad,
        0.0148 * hw * hrob + skin_pad,
        0.0130 * hw * hrob + skin_pad,
        0.0102 * hw * hrob + skin_pad,
    };
    const d_bot_ru = [5]f32{
        -(0.0136 * hw * hrob + skin_pad),
        -(0.0148 * hw * hrob + skin_pad),
        -(0.0144 * hw * hrob + skin_pad),
        -(0.0138 * hw * hrob + skin_pad),
        -(0.0134 * hw * hrob + skin_pad),
    };
    const h_row_t = [4]f32{ 0.0, 0.34, 0.68, 1.0 };

    var H: [4][5]u32 = undefined;
    for (0..5) |c| {
        const mi: usize = if (side > 0) c else 4 - c; // 0 = radial outer, 4 = ulnar outer
        for (0..4) |r| {
            const tr = h_row_t[r];
            const mid_bulge = @sin(tr * std.math.pi);
            var cr = u_rad_uln[mi];
            if (mi == 0) cr += 0.0016 * hw * mid_bulge;
            if (mi == 4) cr -= 0.0016 * hw * mid_bulge;
            const cd = d_bot_ru[mi] * (1.0 - tr) + d_top_ru[mi] * tr;
            // Web saddle steps gently forward in the middle of palmar-dorsal thickness for soft anatomical webs
            const cl = l_rad_uln[mi] + (if (mi >= 1 and mi <= 3) 0.0038 * hsl * mid_bulge else 0.0);
            const pos = handPt(p_wr, h_rad, h_dors, h_dist, cr, cd, cl);
            H[r][c] = try makeHandVert(
                mesh,
                pos,
                @as(f32, @floatFromInt(mi)) / 4.0,
                0.52,
                0.0013,
                0.40,
                0.0,
                b_farm,
                0.0,
                b_hand,
            );
        }
    }

    // Perimeter of H[0..3][0..4] becomes `palm_rings[3]` (14 verts, exact 1:1 phase match!)
    palm_rings[3] = [N_PALM]u32{
        H[0][0], H[0][1], H[0][2], H[0][3], H[0][4],
        H[1][4], H[2][4],
        H[3][4], H[3][3], H[3][2], H[3][1], H[3][0],
        H[2][0], H[1][0],
    };

    // Bridge palm rings 0->1->2->3, leaving the clean 2x2 (8-vert) radial Thumb Socket open!
    for (0..3) |ri| {
        for (0..N_PALM) |k| {
            const nk = (k + 1) % N_PALM;
            const is_thumb_hole = (ri == 0 or ri == 1) and (if (side > 0) (k == 12 or k == 13) else (k == 4 or k == 5));
            if (is_thumb_hole) continue;
            _ = try mesh.addQuad(.{
                .v = .{ palm_rings[ri][k], palm_rings[ri][nk], palm_rings[ri + 1][nk], palm_rings[ri + 1][k] },
                .region = glove_reg,
            });
        }
    }

    // --- 4 Articulated 8-Vert Squircle-Octagon Fingers (1:1 Aligned to `bones/arm.zig` Digits 2..5!) ---
    const FSpec = struct {
        mc_head: [3]f32,
        len_p: f32,
        len_m: f32,
        len_d: f32,
        r_p: f32,
        splay: f32,
        flex_mcp: f32,
        flex_pip: f32,
        flex_dip: f32,
    };
    const fspecs = [4]FSpec{
        .{ .mc_head = .{ 0.0182, 0.0004, 0.0865 }, .len_p = 0.0365, .len_m = 0.0220, .len_d = 0.0155, .r_p = 0.0033, .splay = 0.07, .flex_mcp = 0.16, .flex_pip = 0.24, .flex_dip = 0.14 },
        .{ .mc_head = .{ 0.0042, 0.0024, 0.0888 }, .len_p = 0.0410, .len_m = 0.0255, .len_d = 0.0165, .r_p = 0.0034, .splay = 0.01, .flex_mcp = 0.21, .flex_pip = 0.28, .flex_dip = 0.17 },
        .{ .mc_head = .{ -0.0090, 0.0004, 0.0820 }, .len_p = 0.0375, .len_m = 0.0235, .len_d = 0.0160, .r_p = 0.0031, .splay = -0.05, .flex_mcp = 0.26, .flex_pip = 0.33, .flex_dip = 0.20 },
        .{ .mc_head = .{ -0.0208, -0.0026, 0.0758 }, .len_p = 0.0295, .len_m = 0.0176, .len_d = 0.0148, .r_p = 0.0028, .splay = -0.11, .flex_mcp = 0.31, .flex_pip = 0.38, .flex_dip = 0.23 },
    };

    const rotPalmar = struct {
        fn run(fwd_d: Vec3, dors_d: Vec3, ang: f32) Vec3 {
            return fwd_d.mul(@cos(ang)).add(dors_d.mul(-@sin(ang))).norm();
        }
    }.run;

    // 8-vert squircle octagon matching `H` perimeter order:
    //   0: (-0.72, -0.96), 1: (+0.72, -0.96) [palmar]
    //   2: (+1.00, -0.36), 3: (+0.98, +0.36) [+u side]
    //   4: (+0.72, +0.96), 5: (-0.72, +0.96) [dorsal]
    //   6: (-0.98, +0.36), 7: (-1.00, -0.36) [-u side]
    const oct_u = [8]f32{ -0.72, 0.72, 1.00, 0.98, 0.72, -0.72, -0.98, -1.00 };
    const oct_v = [8]f32{ -0.96, -0.96, -0.36, 0.36, 0.96, 0.96, 0.36, -0.36 };

    for (0..4) |col| {
        const digit: usize = if (side > 0) col else 3 - col; // 0 = index .. 3 = pinky
        const fs = fspecs[digit];

        // Exact 27-bone skeletal joint chain for this digit!
        const mc1 = handPt(p_wr, h_rad, h_dors, h_dist, fs.mc_head[0] * hw, fs.mc_head[1] * hw, fs.mc_head[2] * hsl);
        const f_base_dir = h_dist.add(h_rad.mul(fs.splay)).norm();
        const f_dors0 = h_dors.sub(f_base_dir.mul(h_dors.dot(f_base_dir))).norm();

        const a1 = fs.flex_mcp * curl_k;
        const p_dir = rotPalmar(f_base_dir, f_dors0, a1);
        const p_dors = f_dors0.sub(p_dir.mul(f_dors0.dot(p_dir))).norm();
        const j_pip = mc1.add(p_dir.mul((fs.len_p + 0.0044) * hsl));

        const a2 = a1 + fs.flex_pip * curl_k;
        const m_dir = rotPalmar(f_base_dir, f_dors0, a2);
        const m_dors = f_dors0.sub(m_dir.mul(f_dors0.dot(m_dir))).norm();
        const j_dip = j_pip.add(m_dir.mul((fs.len_m + 0.0034) * hsl));

        const a3 = a2 + fs.flex_dip * curl_k;
        const d_dir = rotPalmar(f_base_dir, f_dors0, a3);
        const d_dors = f_dors0.sub(d_dir.mul(f_dors0.dot(d_dir))).norm();
        const j_tip = j_dip.add(d_dir.mul((fs.len_d + 0.0029) * hsl));

        const r_p = fs.r_p * hw * hrob;
        // Max safe transverse half-width at web keeps clean interdigital clearance (zero adjacent cage clash!)
        const web_span = @abs(u_rad_uln[digit] - u_rad_uln[digit + 1]);
        const max_rx_base = web_span * 0.455;

        const RingStep = struct {
            center: Vec3,
            dors: Vec3,
            fwd_ax: Vec3,
            rx: f32,
            ry_dors: f32,
            ry_palm: f32,
            nail_flat: f32,
        };
        const rx_prox = @min(r_p * 2.18 + 0.0016 * hk, max_rx_base);
        const ry_prox_d = r_p * 2.15 + 0.0018 * hk;
        const ry_prox_p = r_p * 2.45 + 0.0020 * hk;

        const rx_pip = @min(r_p * 2.12 + 0.0015 * hk, max_rx_base * 1.06);
        const ry_pip_d = r_p * 2.12 + 0.0017 * hk;
        const ry_pip_p = r_p * 2.38 + 0.0019 * hk;

        const rx_mid = r_p * 1.92 + 0.0013 * hk;
        const ry_mid_d = r_p * 1.92 + 0.0015 * hk;
        const ry_mid_p = r_p * 2.18 + 0.0017 * hk;

        const rx_dip = r_p * 1.84 + 0.0012 * hk;
        const ry_dip_d = r_p * 1.82 + 0.0014 * hk;
        const ry_dip_p = r_p * 2.04 + 0.0016 * hk;

        const rx_pulp = r_p * 1.72 + 0.0011 * hk;
        const ry_pulp_d = r_p * 1.62 + 0.0013 * hk;
        const ry_pulp_p = r_p * 1.95 + 0.0015 * hk;

        const d_mid_p = p_dors.add(m_dors).norm();
        const d_mid_d = m_dors.add(d_dors).norm();
        const f_steps = [7]RingStep{
            // 0: Proximal phalanx base just distal to web
            .{ .center = mc1.add(p_dir.mul((fs.len_p + 0.0044) * hsl * 0.24)), .dors = p_dors, .fwd_ax = p_dir, .rx = rx_prox, .ry_dors = ry_prox_d, .ry_palm = ry_prox_p, .nail_flat = 0.0 },
            // 1: Proximal shaft mid
            .{ .center = mc1.add(p_dir.mul((fs.len_p + 0.0044) * hsl * 0.64)), .dors = p_dors, .fwd_ax = p_dir, .rx = rx_prox * 0.97, .ry_dors = ry_prox_d * 0.96, .ry_palm = ry_prox_p * 0.96, .nail_flat = 0.0 },
            // 2: PIP joint (subtle sculpted knuckle fullness!)
            .{ .center = j_pip, .dors = d_mid_p, .fwd_ax = p_dir.add(m_dir).norm(), .rx = rx_pip, .ry_dors = ry_pip_d, .ry_palm = ry_pip_p, .nail_flat = 0.0 },
            // 3: Middle phalanx shaft
            .{ .center = j_pip.add(m_dir.mul((fs.len_m + 0.0034) * hsl * 0.54)), .dors = m_dors, .fwd_ax = m_dir, .rx = rx_mid, .ry_dors = ry_mid_d, .ry_palm = ry_mid_p, .nail_flat = 0.0 },
            // 4: DIP joint
            .{ .center = j_dip, .dors = d_mid_d, .fwd_ax = m_dir.add(d_dir).norm(), .rx = rx_dip, .ry_dors = ry_dip_d, .ry_palm = ry_dip_p, .nail_flat = 0.15 },
            // 5: Distal pulp & fingernail plane
            .{ .center = j_dip.add(d_dir.mul((fs.len_d + 0.0029) * hsl * 0.72)), .dors = d_dors, .fwd_ax = d_dir, .rx = rx_pulp, .ry_dors = ry_pulp_d, .ry_palm = ry_pulp_p, .nail_flat = 1.0 },
            // 6: Rounded fingertip cushion extending ~4.2mm past distal ungual tuft!
            .{ .center = j_tip.add(d_dir.mul(0.0044 * hsl + 0.0012 * hk)), .dors = d_dors, .fwd_ax = d_dir, .rx = rx_pulp * 0.72, .ry_dors = ry_pulp_d * 0.70, .ry_palm = ry_pulp_p * 0.72, .nail_flat = 0.35 },
        };

        var ring_prev = [8]u32{
            H[0][col],     H[0][col + 1], H[1][col + 1], H[2][col + 1],
            H[3][col + 1], H[3][col],     H[2][col],     H[1][col],
        };

        for (f_steps, 0..) |st_f, si| {
            // Local transverse axis aligned strictly with `h_u_ortho` so winding matches `ring_prev` on BOTH hands!
            var ax_u = st_f.dors.cross(st_f.fwd_ax).norm();
            if (ax_u.dot(h_u_ortho) < 0.0) ax_u = ax_u.mul(-1.0);
            const ax_v = st_f.dors;

            var ring_cur: [8]u32 = undefined;
            for (0..8) |m| {
                const uu = oct_u[m] * st_f.rx;
                var vv = if (oct_v[m] >= 0.0) oct_v[m] * st_f.ry_dors else oct_v[m] * st_f.ry_palm;
                // Subtle flat dorsal fingernail bed on distal phalanx (`m = 4, 5`)
                if ((m == 4 or m == 5) and st_f.nail_flat > 0.01) {
                    vv -= 0.00075 * hk * st_f.nail_flat;
                }
                const is_nail = (m == 4 or m == 5) and st_f.nail_flat > 0.5;
                const pos = st_f.center.add(ax_u.mul(uu)).add(ax_v.mul(vv));
                ring_cur[m] = try makeHandVert(
                    mesh,
                    pos,
                    (@as(f32, @floatFromInt(digit)) + 0.5) / 4.0,
                    0.56 + 0.06 * @as(f32, @floatFromInt(si)),
                    0.0010,
                    if (is_nail) 0.68 else 0.40,
                    if (is_nail) 0.22 else 0.0,
                    b_farm,
                    0.0,
                    b_hand,
                );
            }
            try mesh.bridgeClosed(&ring_prev, &ring_cur, .body_skin);
            ring_prev = ring_cur;
        }

        // Pure 3-quad rounded fingertip closure (0 triangles, 0 non-manifold edges, outward +f_dir!)
        _ = try mesh.addQuad(.{ .v = .{ ring_prev[0], ring_prev[1], ring_prev[2], ring_prev[7] }, .region = .body_skin });
        _ = try mesh.addQuad(.{ .v = .{ ring_prev[7], ring_prev[2], ring_prev[3], ring_prev[6] }, .region = .body_skin });
        _ = try mesh.addQuad(.{ .v = .{ ring_prev[6], ring_prev[3], ring_prev[4], ring_prev[5] }, .region = .body_skin });
    }

    // --- Articulated 8-Vert Opposed Anatomical Thumb (From 2x2 Radial Thenar Socket -> 1:1 Aligned to 27-Bone Thumb!) ---
    {
        const th_base = handPt(p_wr, h_rad, h_dors, h_dist, 0.0190 * hw, (-0.0044 + 0.0035 * sp.stylize_anime) * hw, (0.0228 + 0.012 * sp.stylize_anime) * hsl);
        const th_mc_dir = h_rad.mul(0.50).add(h_dors.mul(-0.34 * curl_k)).add(h_dist.mul(0.796)).norm();
        const th_dors_raw = h_dors.mul(0.72).add(h_rad.mul(0.69));
        const th_dors = th_dors_raw.sub(th_mc_dir.mul(th_dors_raw.dot(th_mc_dir))).norm();
        const th_palm = th_dors.mul(-1.0);

        const l_mc1 = 0.042 * hsl * (1.0 - 0.18 * sp.stylize_anime);
        const th_mcp = th_base.add(th_mc_dir.mul(l_mc1));

        const th_p_dir = th_mc_dir.mul(0.95).add(th_palm.mul(0.20 * curl_k)).add(h_rad.mul(-0.14)).norm();
        const th_p_j0 = th_mcp.add(th_p_dir.mul(0.0038 * hsl));
        const th_ip = th_p_j0.add(th_p_dir.mul(0.0275 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
        const th_p_dors = th_dors.sub(th_p_dir.mul(th_dors.dot(th_p_dir))).norm();

        const th_d_dir = th_p_dir.mul(0.95).add(th_palm.mul(0.28 * curl_k)).norm();
        const th_d_j0 = th_ip.add(th_d_dir.mul(0.0032 * hsl));
        const th_tip = th_d_j0.add(th_d_dir.mul(0.0195 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
        const th_d_dors = th_dors.sub(th_d_dir.mul(th_dors.dot(th_d_dir))).norm();

        const r_th = 0.0046 * hw * hrob;

        // Exact 8-vertex boundary loop of the 2x2 radial thumb socket (verified CCW outward for BOTH hands!)
        const thumb_socket = if (side > 0)
            [8]u32{
                palm_rings[0][12], palm_rings[0][13], palm_rings[0][0],
                palm_rings[1][0],  palm_rings[2][0],  palm_rings[2][13],
                palm_rings[2][12], palm_rings[1][12],
            }
        else
            [8]u32{
                palm_rings[0][4], palm_rings[0][5], palm_rings[0][6],
                palm_rings[1][6], palm_rings[2][6], palm_rings[2][5],
                palm_rings[2][4], palm_rings[1][4],
            };

        // Corresponding local (u_distal, v_dorsal) pattern around the thumb cross-section (zero twist on BOTH hands!):
        const th_uv_l = [8][2]f32{
            .{ -0.74, 0.72 }, .{ -1.00, 0.00 }, .{ -0.74, -0.72 }, .{ 0.00, -1.00 },
            .{ 0.74, -0.72 }, .{ 1.00, 0.00 },  .{ 0.74, 0.72 },   .{ 0.00, 1.00 },
        };
        const th_uv_r = [8][2]f32{
            .{ -0.74, -0.72 }, .{ -1.00, 0.00 }, .{ -0.74, 0.72 }, .{ 0.00, 1.00 },
            .{ 0.74, 0.72 },   .{ 1.00, 0.00 },  .{ 0.74, -0.72 }, .{ 0.00, -1.00 },
        };
        const th_uv = if (side > 0) th_uv_l else th_uv_r;

        const ThStep = struct {
            center: Vec3,
            dir: Vec3,
            dors: Vec3,
            ru: f32,
            rv_dors: f32,
            rv_palm: f32,
            nail_flat: f32,
            reg: Region,
        };
        const th_steps = [6]ThStep{
            // 0: Plump thenar / 1st metacarpal mid-distal collar (encloses APB, FPB, Adductor Pollicis & MC1!)
            .{
                .center = th_base.add(th_mc_dir.mul(l_mc1 * 0.62)).add(th_palm.mul(0.0022 * hw)),
                .dir = th_mc_dir,
                .dors = th_dors,
                .ru = r_th * 2.75 + 0.0032 * hk,
                .rv_dors = r_th * 2.20 + 0.0026 * hk,
                .rv_palm = r_th * 2.95 + 0.0034 * hk,
                .nail_flat = 0.0,
                .reg = glove_reg,
            },
            // 1: Thumb MCP knuckle (sculpted transition from thenar heel into free thumb!)
            .{
                .center = th_mcp.add(th_palm.mul(0.0010 * hw)),
                .dir = th_mc_dir.add(th_p_dir).norm(),
                .dors = th_dors.add(th_p_dors).norm(),
                .ru = r_th * 2.35 + 0.0022 * hk,
                .rv_dors = r_th * 2.02 + 0.0020 * hk,
                .rv_palm = r_th * 2.38 + 0.0024 * hk,
                .nail_flat = 0.0,
                .reg = .body_skin,
            },
            // 2: Thumb proximal phalanx shaft
            .{
                .center = th_p_j0.add(th_p_dir.mul(0.0275 * hsl * (1.0 - 0.18 * sp.stylize_anime) * 0.52)),
                .dir = th_p_dir,
                .dors = th_p_dors,
                .ru = r_th * 2.06 + 0.0018 * hk,
                .rv_dors = r_th * 1.86 + 0.0018 * hk,
                .rv_palm = r_th * 2.14 + 0.0020 * hk,
                .nail_flat = 0.0,
                .reg = .body_skin,
            },
            // 3: Thumb IP joint
            .{
                .center = th_ip,
                .dir = th_p_dir.add(th_d_dir).norm(),
                .dors = th_p_dors.add(th_d_dors).norm(),
                .ru = r_th * 2.02 + 0.0017 * hk,
                .rv_dors = r_th * 1.82 + 0.0017 * hk,
                .rv_palm = r_th * 2.08 + 0.0019 * hk,
                .nail_flat = 0.15,
                .reg = .body_skin,
            },
            // 4: Thumb distal pulp & wide fingernail bed
            .{
                .center = th_d_j0.add(th_d_dir.mul(0.0195 * hsl * (1.0 - 0.18 * sp.stylize_anime) * 0.66)),
                .dir = th_d_dir,
                .dors = th_d_dors,
                .ru = r_th * 1.92 + 0.0016 * hk,
                .rv_dors = r_th * 1.62 + 0.0015 * hk,
                .rv_palm = r_th * 2.04 + 0.0018 * hk,
                .nail_flat = 1.0,
                .reg = .body_skin,
            },
            // 5: Rounded thumb tip extending ~4.8mm past distal ungual tuft!
            .{
                .center = th_tip.add(th_d_dir.mul(0.0048 * hsl + 0.0014 * hk)),
                .dir = th_d_dir,
                .dors = th_d_dors,
                .ru = r_th * 1.38 + 0.0012 * hk,
                .rv_dors = r_th * 1.18 + 0.0011 * hk,
                .rv_palm = r_th * 1.44 + 0.0013 * hk,
                .nail_flat = 0.35,
                .reg = .body_skin,
            },
        };

        var t_prev = thumb_socket;
        for (th_steps, 0..) |ts, ti| {
            // u_ax points from wrist-side toward web-side (+h_dist projected orthogonal to ts.dir & ts.dors)
            const u_raw = h_dist.sub(ts.dir.mul(h_dist.dot(ts.dir))).sub(ts.dors.mul(h_dist.dot(ts.dors)));
            const u_ax = if (u_raw.dot(u_raw) > 1e-6) u_raw.norm() else ts.dir.cross(ts.dors).norm();
            const v_ax = ts.dors;

            var t_cur: [8]u32 = undefined;
            for (0..8) |m| {
                const uu = th_uv[m][0] * ts.ru;
                var vv = if (th_uv[m][1] >= 0.0) th_uv[m][1] * ts.rv_dors else th_uv[m][1] * ts.rv_palm;
                const is_nail = th_uv[m][1] > 0.65 and ts.nail_flat > 0.5;
                if (th_uv[m][1] > 0.65 and ts.nail_flat > 0.01) {
                    vv -= 0.0009 * hk * ts.nail_flat;
                }
                const pos = ts.center.add(u_ax.mul(uu)).add(v_ax.mul(vv));
                t_cur[m] = try makeHandVert(
                    mesh,
                    pos,
                    0.12,
                    0.48 + 0.07 * @as(f32, @floatFromInt(ti)),
                    0.0011,
                    if (is_nail) 0.70 else 0.40,
                    if (is_nail) 0.24 else 0.0,
                    b_farm,
                    0.0,
                    b_hand,
                );
            }
            try mesh.bridgeClosed(&t_prev, &t_cur, ts.reg);
            t_prev = t_cur;
        }

        // Pure 3-quad rounded thumb tip cap!
        _ = try mesh.addQuad(.{ .v = .{ t_prev[0], t_prev[1], t_prev[2], t_prev[7] }, .region = .body_skin });
        _ = try mesh.addQuad(.{ .v = .{ t_prev[7], t_prev[2], t_prev[3], t_prev[6] }, .region = .body_skin });
        _ = try mesh.addQuad(.{ .v = .{ t_prev[6], t_prev[3], t_prev[4], t_prev[5] }, .region = .body_skin });
    }
}

pub fn buildBody(mesh: *QuadMesh, sp: CharSpec) !BodyResult {
    // 100% strictly monotonic landmark-derived torso rings (valid for EVERY ANSUR II male/female/stylized stature!)
    const y_col_top = @min(sp.y_neck_base + 0.008, sp.y_chin - 0.032);
    const y_neck_top = sp.y_chin - 0.011;
    const row_ys = [_]f32{
        sp.y_crotch + 0.012,                                   // 0: pelvis bottom
        (sp.y_crotch + 0.012) * 0.50 + sp.y_hip_wide * 0.50,   // 1: lower glute pole
        sp.y_hip_wide,                                         // 2: hip widest / glute
        sp.y_hip_wide * 0.50 + sp.y_iliac * 0.50,              // 3: upper hip
        sp.y_iliac,                                            // 4: iliac crest
        sp.y_iliac * 0.48 + sp.y_waist * 0.52,                 // 5: lower waist
        sp.y_waist,                                            // 6: waist
        sp.y_waist * 0.50 + sp.y_underbust * 0.50,             // 7: lower rib
        sp.y_underbust,                                        // 8: underbust
        sp.y_underbust * 0.48 + sp.y_bust * 0.52,              // 9: lower bust
        sp.y_bust,                                             // 10: bust apex
        sp.y_bust * 0.52 + sp.y_axilla * 0.48,                 // 11: upper chest slope
        sp.y_axilla,                                           // 12: armhole bottom
        sp.y_axilla * 0.50 + sp.y_shoulder * 0.50,             // 13: armhole mid
        sp.y_shoulder,                                         // 14: armhole top / acromion
        sp.y_shoulder * 0.38 + (sp.y_clavicle + 0.005) * 0.62, // 15: smooth acromial-clavicular dome
        sp.y_clavicle + 0.005,                                 // 16: clavicle / upper shoulder roof
        (sp.y_clavicle + 0.005) * 0.52 + y_col_top * 0.48,     // 17: concave trapezius collar transition
        y_col_top,                                             // 18: smooth cylindrical neck base
        y_col_top * 0.67 + y_neck_top * 0.33,                  // 19: lower-mid cylindrical neck
        y_col_top * 0.33 + y_neck_top * 0.67,                  // 20: upper-mid neck / laryngeal level
        y_neck_top,                                            // 21: hyoid / submandibular neck top (strictly below mandible!)
    };
    const AH: usize = 12; // armhole bottom ring

    var rings: [row_ys.len][N_TORSO]u32 = undefined;
    var row_regs: [row_ys.len]Region = undefined;

    for (row_ys, 0..) |ry, ri| {
        var rep_reg: Region = .body_skin;
        for (0..N_TORSO) |k| {
            const theta = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, N_TORSO));
            const tp = torsoPoint(sp, ry, theta);
            rep_reg = tp.region;
            var v: Vertex = .{
                .pos = tp.p,
                .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, N_TORSO), ry / sp.height },
                .outline_w = tp.outline,
                .spec = 0.45,
            };
            qm.setBone2(&v, tp.b0, tp.w0, tp.b1, tp.w1);
            rings[ri][k] = try mesh.addVert(v);
        }
        row_regs[ri] = rep_reg;
    }

    // Bridge torso rings, leaving clean 2x3 shoulder armhole windows at rows AH..AH+2, cols 4..6 (left) & 17..19 (right)!
    for (0..row_ys.len - 1) |ri| {
        const reg = row_regs[ri];
        for (0..N_TORSO) |k| {
            const next_k = (k + 1) % N_TORSO;
            const is_arm_row = (ri == AH or ri == AH + 1);
            const is_left_hole = is_arm_row and (k >= 4 and k <= 6);
            const is_right_hole = is_arm_row and (k >= 17 and k <= 19);
            if (is_left_hole or is_right_hole) continue;
            _ = try mesh.addQuad(.{
                .v = .{ rings[ri][k], rings[ri][next_k], rings[ri + 1][next_k], rings[ri + 1][k] },
                .region = reg,
            });
        }
    }

    // --- Branch Left & Right Legs cleanly from Ring 0 via 3-vertex anatomical perineal bridge ---
    var c1v: Vertex = .{ .pos = Vec3.init(0, sp.y_crotch, 0.044), .outline_w = 0.0018 };
    var c2v: Vertex = .{ .pos = Vec3.init(0, sp.y_crotch - 0.005, 0.000), .outline_w = 0.0018 };
    var c3v: Vertex = .{ .pos = Vec3.init(0, sp.y_crotch + 0.002, -0.048), .outline_w = 0.0018 };
    qm.setBone1(&c1v, .pelvis);
    qm.setBone1(&c2v, .pelvis);
    qm.setBone1(&c3v, .pelvis);
    const c1 = try mesh.addVert(c1v);
    const c2 = try mesh.addVert(c2v);
    const c3 = try mesh.addVert(c3v);

    var left_leg_root: [N_LEG]u32 = undefined;
    for (0..13) |i| left_leg_root[i] = rings[0][i]; // 0..12
    left_leg_root[13] = c3;
    left_leg_root[14] = c2;
    left_leg_root[15] = c1;

    var right_leg_root: [N_LEG]u32 = undefined;
    right_leg_root[0] = rings[0][0];
    right_leg_root[1] = c1;
    right_leg_root[2] = c2;
    right_leg_root[3] = c3;
    for (0..12) |i| right_leg_root[4 + i] = rings[0][12 + i]; // 12..23

    try buildLeg(mesh, sp, left_leg_root, 1.0);
    try buildLeg(mesh, sp, right_leg_root, -1.0);

    // --- Branch Left & Right Arms cleanly from the 10-vertex shoulder sockets ---
    const left_socket = [N_ARM]u32{
        rings[AH][4],     rings[AH][5],     rings[AH][6],     rings[AH][7],
        rings[AH + 1][7], rings[AH + 2][7],
        rings[AH + 2][6], rings[AH + 2][5], rings[AH + 2][4],
        rings[AH + 1][4],
    };
    const right_socket = [N_ARM]u32{
        rings[AH][17],     rings[AH][18],     rings[AH][19],     rings[AH][20],
        rings[AH + 1][20], rings[AH + 2][20],
        rings[AH + 2][19], rings[AH + 2][18], rings[AH + 2][17],
        rings[AH + 1][17],
    };
    try buildArm(mesh, sp, left_socket, 1.0);
    try buildArm(mesh, sp, right_socket, -1.0);

    return .{ .neck_ring = rings[row_ys.len - 1] };
}
