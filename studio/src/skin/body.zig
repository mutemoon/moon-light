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

/// Evaluates anatomical torso cross-section point at height `y` and azimuth `theta` (0 = +Z front, pi/2 = +X left).
fn torsoPoint(sp: CharSpec, row_y: f32, theta: f32) struct { p: Vec3, region: Region, b0: Bone, w0: f32, b1: Bone, w1: f32, outline: f32 } {
    const sx = @sin(theta);
    const cz = @cos(theta);
    const front = @max(0.0, cz);
    const back = @max(0.0, -cz);

    // Spinal S-curve center offset in Z (lumbar lordosis forward at waist, thoracic kyphosis back at upper chest,
    // physiological cervical lordosis centered around the true cervical column!)
    const neck_t = smoothstep(sp.y_clavicle, sp.y_chin, row_y);
    const neck_lordosis = (-0.004 * (1.0 - 0.45 * sp.stylize_anime)) * neck_t + 0.0045 * @sin(neck_t * std.math.pi);
    const z_center = sp.lumbar_curve * gauss(row_y - sp.y_waist, 0.09) -
        0.014 * gauss(row_y - sp.y_bust, 0.10) -
        0.006 * gauss(row_y - sp.y_hip_wide, 0.07) +
        neck_lordosis;

    // Piecewise smooth anatomical radii (rx, rz_front, rz_back) across vertical landmarks
    var rx: f32 = sp.waist_rx;
    var rzf: f32 = sp.waist_rz;
    var rzb: f32 = sp.waist_rz;

    if (row_y < sp.y_waist) {
        // Pelvis -> iliac -> waist (smooth continuous hip contour; softer curves on anime female, lean athletic on male!)
        const t = smoothstep(sp.y_crotch, sp.y_waist, row_y);
        const hip_bell = gauss(row_y - sp.y_hip_wide, 0.085);
        const iliac_bell = gauss(row_y - sp.y_iliac, 0.060);
        const hip_flare: f32 = 0.010 * (1.0 - 0.55 * sp.stylize_anime) * (1.0 - 0.55 * sp.sex);
        rx = sp.waist_rx + (sp.hip_rx - sp.waist_rx) * (1.0 - t) * 0.88 + hip_flare * hip_bell + 0.003 * (1.0 - sp.sex) * iliac_bell;
        const y_belly = sp.y_hip_wide * 0.40 + sp.y_iliac * 0.60;
        rzf = sp.waist_rz + (sp.hip_rz_front - sp.waist_rz) * (1.0 - t) + 0.005 * (1.0 - 0.5 * sp.sex) * gauss(row_y - y_belly, 0.055);
        rzb = sp.waist_rz + (sp.hip_rz_back - sp.waist_rz) * (1.0 - t) * 0.74 + 0.012 * gauss(row_y - (sp.y_hip_wide - 0.008), 0.072);
    } else if (row_y < sp.y_shoulder) {
        // Waist -> ribcage -> bust -> broad level shoulder shelf
        const t = smoothstep(sp.y_waist, sp.y_shoulder, row_y);
        rx = sp.waist_rx + (sp.shoulder_x * 0.94 - sp.waist_rx) * std.math.pow(f32, t, 0.80);
        rx += 0.007 * gauss(row_y - sp.y_bust, 0.065);
        rzf = sp.waist_rz + (sp.chest_rz - sp.waist_rz) * smoothstep(sp.y_waist, sp.y_bust, row_y) * (1.0 - 0.22 * smoothstep(sp.y_bust + 0.03, sp.y_shoulder, row_y));
        rzb = sp.waist_rz + (sp.chest_rz * 0.96 - sp.waist_rz) * smoothstep(sp.y_waist, sp.y_axilla, row_y) * (1.0 - 0.18 * smoothstep(sp.y_axilla, sp.y_shoulder, row_y));
    } else if (row_y < sp.y_clavicle) {
        // Broad level shoulder roof spanning full clavicle & acromion (ZERO clavicle poke-through!)
        const t = smoothstep(sp.y_shoulder, sp.y_clavicle, row_y);
        const sh_rx = sp.shoulder_x * 0.94;
        const clav_rx = sp.shoulder_x * (0.88 - 0.05 * sp.stylize_anime);
        rx = sh_rx + (clav_rx - sh_rx) * t;
        const sh_rz = sp.chest_rz * 0.74;
        const clav_rz = sp.chest_rz * 0.62;
        rzf = sh_rz + (clav_rz - sh_rz) * t;
        rzb = sh_rz * 0.96 + (clav_rz * 0.98 - sh_rz * 0.96) * t;
    } else if (row_y < sp.y_neck_base) {
        // C1-SMOOTH CONCAVE CERVICO-ACROMIAL COLLAR (`y_clavicle` -> `y_neck_base`):
        // Sweeps in a crisp concave L-curve from horizontal clavicle/acromion into the cylindrical neck!
        const t = smoothstep(sp.y_clavicle, sp.y_neck_base, row_y);
        const clav_rx = sp.shoulder_x * (0.86 - 0.05 * sp.stylize_anime);
        const neck_base_rx = sp.neck_rx * (1.16 - 0.11 * sp.stylize_anime);
        rx = neck_base_rx + (clav_rx - neck_base_rx) * std.math.pow(f32, 1.0 - t, 1.80 + 0.95 * sp.stylize_anime);
        const clav_rz = sp.chest_rz * 0.62;
        const neck_base_rz = sp.neck_rz * (1.15 - 0.05 * sp.stylize_anime);
        rzf = neck_base_rz * 0.98 + (clav_rz - neck_base_rz * 0.98) * std.math.pow(f32, 1.0 - t, 1.45 + 0.55 * sp.stylize_anime);
        rzb = neck_base_rz * 1.12 + (clav_rz * 1.02 - neck_base_rz * 1.12) * std.math.pow(f32, 1.0 - t, 1.40 + 0.55 * sp.stylize_anime);
    } else {
        // DISTINCT VERTICAL CYLINDRICAL HUMAN NECK (`y_neck_base` -> `y_chin - 0.011`):
        // Clean vertical column seated smoothly outside cervical muscles with gentle collar fillet at base!
        const tn = smoothstep(sp.y_neck_base, sp.y_chin - 0.011, row_y);
        const base_flare = (0.16 - 0.12 * sp.stylize_anime) * std.math.pow(f32, 1.0 - tn, 2.2);
        const mid_waist = @sin(tn * std.math.pi);
        rx = sp.neck_rx * (1.06 + base_flare - 0.030 * mid_waist);
        rzf = sp.neck_rz * (1.02 + base_flare * 0.42 - 0.020 * mid_waist);
        rzb = sp.neck_rz * (1.16 + base_flare * 0.45 + 0.04 * tn);
    }

    // Superellipse-like cross-section: torso is wider/flatter front-and-back, softer at hips/neck
    const flat_k: f32 = 0.08 * (1.0 - smoothstep(sp.y_clavicle, sp.y_neck_base + 0.02, row_y));
    var x = sx * rx * (1.0 + flat_k * sx * sx);
    var z = z_center + (if (cz >= 0) cz * rzf else cz * rzb);

    // --- Fine First-Principles Anatomical Surface Sculpting ---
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
    z -= 0.006 * midline * front * gauss(row_y - sp.y_bust, 0.045);
    z -= 0.003 * midline * front * gauss(row_y - (sp.y_waist - 0.03), 0.055);

    // 3) Clavicle ridge + suprasternal notch pit (crucial anime/Yoimiya collarbone elegance!)
    const clav_y = sp.y_clavicle - 0.012 * smoothstep(0.02, 0.12, @abs(x));
    const clav_band = gauss(row_y - clav_y, 0.012) * smoothstep(0.018, 0.045, @abs(x)) * (1.0 - smoothstep(0.11, 0.15, @abs(x)));
    z += sp.clavicle_prominence * clav_band * smoothstep(0.25, 0.80, front);
    // Suprasternal hollow at front neck base (soft organic dip, never a sharp crease!)
    z -= 0.0030 * gauss(x, 0.020) * gauss(row_y - (sp.y_clavicle + 0.006), 0.018) * front;

    // 4) Sternocleidomastoid V-line on slender neck
    const scm_x = 0.012 + 0.024 * smoothstep(sp.y_neck_base, sp.y_chin, row_y);
    const scm = gauss(@abs(x) - scm_x, 0.010) * smoothstep(sp.y_neck_base - 0.01, sp.y_neck_base + 0.02, row_y) * (1.0 - smoothstep(sp.y_chin - 0.01, sp.y_chin + 0.01, row_y));
    z += 0.0022 * scm * smoothstep(0.1, 0.8, front);

    // 5) Posterior spinal furrow (erector spinae groove) & gluteal cleft / double-curve
    const spine_groove = gauss(x, 0.020) * back * smoothstep(sp.y_hip_wide - 0.04, sp.y_waist, row_y) * (1.0 - smoothstep(sp.y_axilla, sp.y_neck_base, row_y));
    z += 0.011 * spine_groove; // pushes inward (+Z) along back midline!
    // Gluteal volume + cleft (refined natural S-curve without protruding shelf)
    const glute_vert = gauss(row_y - (sp.y_hip_wide - 0.010), 0.068);
    const glute_lat = gauss(@abs(x) - 0.058, 0.048);
    z -= 0.0085 * glute_vert * glute_lat * smoothstep(0.2, 0.85, back);
    z += 0.011 * gauss(x, 0.016) * gauss(row_y - (sp.y_hip_wide - 0.018), 0.060) * back;

    // 6) Scapula hint on upper back
    const scap = gauss(@abs(x) - 0.058, 0.032) * gauss(row_y - (sp.y_bust + 0.03), 0.045) * back;
    z -= 0.005 * scap;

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
    } else if (row_y < sp.y_neck_base) {
        // Lateral shoulder/clavicle roof binds smoothly to clavicle (NOT neck!), while central collar blends chest->neck!
        const lat_sh = smoothstep(sp.neck_rx * 1.05, sp.shoulder_x * 0.72, @abs(x));
        if (lat_sh > 0.05) {
            const b_cl: Bone = if (x >= 0.0) .clavicle_l else .clavicle_r;
            const t_sh = smoothstep(sp.y_axilla, sp.y_shoulder, row_y);
            b0 = .chest;
            b1 = b_cl;
            w1 = t_sh * lat_sh * 0.85;
            w0 = 1.0 - w1;
        } else {
            const t = smoothstep(sp.y_clavicle, sp.y_neck_base, row_y);
            b0 = .chest;
            b1 = .neck;
            w0 = 1.0 - t;
            w1 = t;
        }
    } else {
        const t = smoothstep(sp.y_neck_base, sp.y_chin, row_y);
        b0 = .neck;
        b1 = .head;
        w0 = 1.0 - t;
        w1 = t;
    }

    // Strictly monotonic ANSUR II thoracic-inlet & nuchal lift:
    //   Rises smoothly from `y_axilla` to `y_clavicle` so the posterior C7 / upper-trapezius collar starts
    //   cleanly above `trapezius_upper`, then tapers gently toward `y_chin - 0.011` so `neck_ring` ALWAYS stays
    //   strictly below `head.zig` `rings[0..2]` with ZERO posterior occipital Z-pleating!
    const side = @abs(sx);
    const up_inlet = smoothstep(sp.y_axilla + 0.010, sp.y_clavicle + 0.004, row_y);
    const neck_taper = 1.0 - 0.38 * smoothstep(sp.y_clavicle + 0.006, sp.y_chin - 0.011, row_y);
    const post_amp = 0.022 * (1.0 - 0.72 * sp.stylize_anime) + 0.004 * sp.sex;
    const post_lift = post_amp * up_inlet * neck_taper *
        smoothstep(-0.10, 0.85, back + 0.42 * side) *
        (1.0 - smoothstep(sp.shoulder_x * 0.58, sp.shoulder_x * 0.96, @abs(x))) -
        0.0015 * front * smoothstep(sp.y_neck_base, sp.y_chin - 0.011, row_y);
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
        .{ .y = sp.y_crotch - 0.030 * hk, .cx = side * (sp.hip_x * 1.04), .cz = -0.002, .rx = sp.thigh_rx * 1.07, .rzf = sp.thigh_rz * 1.04, .rzb = sp.thigh_rz * 1.12 },
        .{ .y = sp.y_crotch * 0.67 + sp.y_knee * 0.33, .cx = side * (sp.hip_x * 1.01), .cz = 0.004, .rx = sp.thigh_rx * 0.99, .rzf = sp.thigh_rz * 1.01, .rzb = sp.thigh_rz * 1.01 },
        .{ .y = sp.y_crotch * 0.36 + sp.y_knee * 0.64, .cx = side * (sp.hip_x * 0.95), .cz = 0.007, .rx = sp.thigh_rx * 0.84, .rzf = sp.thigh_rz * 0.86, .rzb = sp.thigh_rz * 0.85, .vmo_k = 0.35 },
        .{ .y = sp.y_knee + 0.054 * hk, .cx = side * (sp.hip_x * 0.912), .cz = 0.009, .rx = sp.knee_r * 1.08, .rzf = sp.knee_r * 1.07, .rzb = sp.knee_r * 1.03, .knee_k = 0.30, .vmo_k = 0.85 },
        .{ .y = sp.y_knee + 0.020 * hk, .cx = side * (sp.hip_x * 0.902), .cz = 0.009, .rx = sp.knee_r * 1.00, .rzf = sp.knee_r * 1.06, .rzb = sp.knee_r * 0.98, .knee_k = 0.82, .vmo_k = 0.42 },
        .{ .y = sp.y_knee - 0.004 * hk, .cx = side * (sp.hip_x * 0.896), .cz = 0.008, .rx = sp.knee_r * 0.97, .rzf = sp.knee_r * 1.05, .rzb = sp.knee_r * 0.94, .knee_k = 1.0, .vmo_k = 0.15 },
        .{ .y = y_shin_top, .cx = side * (sp.hip_x * 0.892), .cz = 0.002, .rx = sp.knee_r * 0.96, .rzf = sp.knee_r * 0.95, .rzb = sp.knee_r * 0.96, .knee_k = 0.30, .lat_calf = 0.32, .med_calf = 0.24, .shin_s = 0.25 },
        // Asymmetric Gastrocnemius -> Concave Supramalleolar Achilles Bow -> Protruding Rounded Calcaneal Heel!
        .{ .y = y_ank + shin_span * 0.85, .cx = side * (sp.hip_x * 0.892), .cz = -0.003, .rx = sp.calf_rx * 0.94, .rzf = sp.calf_rz * 0.93, .rzb = sp.calf_rz * 1.04, .lat_calf = 0.78, .med_calf = 0.56, .shin_s = 0.55 },
        .{ .y = y_ank + shin_span * 0.71, .cx = side * (sp.hip_x * 0.890), .cz = -0.005, .rx = sp.calf_rx * 1.02, .rzf = sp.calf_rz * 0.94, .rzb = sp.calf_rz * 1.08, .lat_calf = 1.00, .med_calf = 0.88, .shin_s = 0.85 },
        .{ .y = y_ank + shin_span * 0.58, .cx = side * (sp.hip_x * 0.884), .cz = -0.007, .rx = sp.calf_rx * 1.01, .rzf = sp.calf_rz * 0.91, .rzb = sp.calf_rz * 1.06, .lat_calf = 0.80, .med_calf = 1.00, .shin_s = 1.00 },
        .{ .y = y_ank + shin_span * 0.44, .cx = side * (sp.hip_x * 0.876), .cz = -0.008, .rx = sp.calf_rx * 0.84, .rzf = sp.calf_rz * 0.81, .rzb = sp.calf_rz * 0.88, .lat_calf = 0.46, .med_calf = 0.54, .shin_s = 0.90, .ach_k = 0.22 },
        .{ .y = y_ank + shin_span * 0.30, .cx = side * (sp.hip_x * 0.868), .cz = z_an, .rx = sp.calf_rx * 0.65, .rzf = sp.calf_rz * 0.68, .rzb = 0.176 * fl, .lat_calf = 0.18, .med_calf = 0.16, .shin_s = 0.68, .ach_k = 0.56 },
        // Restrained Natural Achilles Concave Waist (`rzb = 0.160*fl`) curving gently onto Calcaneus (`0.208*fl`)!
        .{ .y = y_ank + 0.056 * hk, .cx = side * (sp.hip_x * 0.862), .cz = z_an, .rx = sp.ankle_rx * 0.98, .rzf = 0.138 * fl, .rzb = 0.165 * fl, .shin_s = 0.30, .ach_k = 0.80 },
        .{ .y = y_ank + 0.022 * hk, .cx = side * (sp.hip_x * 0.860), .cz = z_an, .rx = sp.ankle_rx * 0.92, .rzf = 0.144 * fl, .rzb = 0.160 * fl, .shin_s = 0.08, .ach_k = 1.00, .med_mal = 0.42 },
        .{ .y = y_ank + 0.004 * hk, .cx = side * (sp.hip_x * 0.858), .cz = z_an, .rx = sp.ankle_rx * 0.94, .rzf = 0.150 * fl, .rzb = 0.176 * fl, .ach_k = 0.94, .med_mal = 0.96, .lat_mal = 0.36 },
        .{ .y = y_ank - 0.011 * hk, .cx = side * (sp.hip_x * 0.861), .cz = z_an, .rx = sp.ankle_rx * 0.94, .rzf = 0.158 * fl, .rzb = 0.206 * fl, .ach_k = 0.68, .med_mal = 0.16, .lat_mal = 0.94 },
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
        // F0: Sub-malleolar neck & upper rounded posterior calcaneal dome (`bot_z = -0.244*fl`, natural gentle heel curve!)
        .{
            .top_y = 0.0505 * hk,
            .top_z = z_an + 0.164 * fl,
            .bot_y = 0.0365 * hk,
            .bot_z = z_an - 0.244 * fl,
            .rx_in = 0.122 * fl,
            .rx_out = 0.122 * fl,
            .z_in_shift = 0.0,
            .z_out_shift = -0.005 * fl,
            .arch_lift = 0.0,
            .arch_tuck = 0.0,
            .flat_sole = 0.04,
            .shin_w = 0.22,
            .uv_v = 0.156,
            .heel_blush = 0.28,
        },
        // F1: Plump Spherical/Egg-Shaped Calcaneal Heel Apex (`bot_z = -0.258*fl`, balanced natural posterior heel bulb!)
        .{
            .top_y = 0.0462 * hk * flat_s,
            .top_z = z_an + 0.196 * fl,
            .bot_y = 0.0215 * hk,
            .bot_z = z_an - 0.258 * fl,
            .rx_in = 0.125 * fl,
            .rx_out = 0.126 * fl,
            .z_in_shift = 0.003 * fl,
            .z_out_shift = -0.006 * fl,
            .arch_lift = 0.0,
            .arch_tuck = 0.0,
            .flat_sole = 0.12,
            .shin_w = 0.0,
            .uv_v = 0.145,
            .heel_blush = 0.50,
        },
        // F1B: Smooth circular posterior-inferior heel turn (`bot_y = 0.0058*hk`, eliminates vertical heel-floor corner!)
        .{
            .top_y = 0.0428 * hk * flat_s,
            .top_z = z_an + 0.224 * fl,
            .bot_y = 0.0058 * hk,
            .bot_z = z_an - 0.228 * fl,
            .rx_in = 0.130 * fl,
            .rx_out = 0.132 * fl,
            .z_in_shift = 0.004 * fl,
            .z_out_shift = -0.008 * fl,
            .arch_lift = 0.0,
            .arch_tuck = 0.0,
            .flat_sole = 0.28,
            .shin_w = 0.0,
            .uv_v = 0.136,
            .heel_blush = 0.48,
        },
        // F2: Grounded rounded plantar heel pad (`bot_y = 0.0005`) + sleek dorsal instep!
        .{
            .top_y = 0.0395 * hk * flat_s,
            .top_z = z_an + 0.256 * fl,
            .bot_y = 0.0005,
            .bot_z = z_an - 0.158 * fl,
            .rx_in = 0.136 * fl,
            .rx_out = 0.138 * fl,
            .z_in_shift = 0.006 * fl,
            .z_out_shift = -0.010 * fl,
            .arch_lift = 0.0035 * hk,
            .arch_tuck = 0.006 * fl,
            .flat_sole = 0.48,
            .shin_w = 0.0,
            .uv_v = 0.127,
            .heel_blush = 0.40,
        },
        // F2B: Anterior Rim of Spherical Calcaneal Heel Pad rising into Lateral & High Medial Arch!
        .{
            .top_y = 0.0362 * hk * flat_s,
            .top_z = z_an + 0.296 * fl,
            .bot_y = 0.0024 * hk,
            .bot_z = z_an + 0.016 * fl,
            .rx_in = 0.146 * fl,
            .rx_out = 0.146 * fl,
            .z_in_shift = 0.009 * fl,
            .z_out_shift = -0.014 * fl,
            .arch_lift = 0.0140 * hk,
            .arch_tuck = 0.019 * fl,
            .flat_sole = 0.68,
            .shin_w = 0.0,
            .uv_v = 0.116,
            .heel_blush = 0.10,
        },
        // F3: High Carved-In Medial Longitudinal Arch Peak & Subtle Lateral Calcaneocuboid Arch!
        .{
            .top_y = 0.0326 * hk * flat_s,
            .top_z = z_an + 0.352 * fl,
            .bot_y = 0.0034 * hk,
            .bot_z = z_an + 0.198 * fl,
            .rx_in = 0.152 * fl,
            .rx_out = 0.152 * fl,
            .z_in_shift = 0.014 * fl,
            .z_out_shift = -0.018 * fl,
            .arch_lift = 0.0180 * hk,
            .arch_tuck = 0.025 * fl,
            .flat_sole = 0.80,
            .shin_w = 0.0,
            .uv_v = 0.104,
            .heel_blush = 0.04,
        },
        // F4: Distal Metatarsal Shafts (arch sweeping down toward wide forefoot ball)
        .{
            .top_y = 0.0278 * hk * flat_s,
            .top_z = z_an + 0.436 * fl,
            .bot_y = 0.0014 * hk,
            .bot_z = z_an + 0.372 * fl,
            .rx_in = 0.156 * fl,
            .rx_out = 0.155 * fl,
            .z_in_shift = 0.024 * fl,
            .z_out_shift = -0.030 * fl,
            .arch_lift = 0.0068 * hk,
            .arch_tuck = 0.008 * fl,
            .flat_sole = 0.90,
            .shin_w = 0.0,
            .uv_v = 0.090,
            .heel_blush = 0.16,
        },
        // F5: Weight-Bearing Forefoot Metatarsal Ball Pad (extends to base of proximal phalanges, cf. Ref 2!)
        .{
            .top_y = 0.0228 * hk * flat_s,
            .top_z = z_an + 0.526 * fl,
            .bot_y = 0.0005,
            .bot_z = z_an + 0.514 * fl,
            .rx_in = 0.156 * fl,
            .rx_out = 0.154 * fl,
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

/// Builds one sculpted 10-vert arm + graceful 5-finger articulated hand starting from its 10-vert shoulder socket.
fn buildArm(mesh: *QuadMesh, sp: CharSpec, socket: [N_ARM]u32, side: f32) !void {
    const js = sp.joints();
    const b_clav: Bone = if (side > 0) .clavicle_l else .clavicle_r;
    const b_uarm: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
    const b_farm: Bone = if (side > 0) .forearm_l else .forearm_r;
    const b_hand: Bone = if (side > 0) .hand_l else .hand_r;

    const p_sh = js[@intFromEnum(b_uarm)];
    const p_el = js[@intFromEnum(b_farm)];
    const p_wr = js[@intFromEnum(b_hand)];

    // Construct clean anatomical frame along arm: dir = shoulder->elbow, back = -Z, up = perpendicular
    const dir_u = p_el.sub(p_sh).norm();
    const dir_f = p_wr.sub(p_el).norm();
    const fwd = Vec3.init(0, 0, 1);

    // Match the 10-vertex socket angular distribution around the arm axis!
    // Recall left socket order:
    // 0: bottom-front, 1: bottom-midfront, 2: bottom-midback, 3: bottom-back,
    // 4: mid-back, 5: top-back, 6: top-midback, 7: top-midfront, 8: top-front, 9: mid-front.
    // Right socket order:
    // 0: bottom-back, 1: bottom-midback, 2: bottom-midfront, 3: bottom-front,
    // 4: mid-front, 5: top-front, 6: top-midfront, 7: top-midback, 8: top-back, 9: mid-back.
    // Notice for BOTH sides, if we define local 2D cross-section axes (u_axis, v_axis):
    //   v_axis = up perpendicular to arm (points toward +Y/deltoid top)
    //   u_axis = side > 0 ? (-Z) : (+Z)   (so k=0->3 moves along +u_axis, k=5->8 moves along -u_axis!)
    // Let's verify exact positions of k=0..9 in (u, v) ellipse coordinates:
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
    const hand_dir = dir_f.add(Vec3.init(side * 0.14, -0.05, 0.08)).norm();

    const glove_reg: Region = if (sp.style_mode == .anime_base and side > 0) .cloth_drk else .body_skin;
    const wrap_reg: Region = if (sp.style_mode == .anime_base and side > 0) .cloth_sec else .body_skin;

    const arm_k = (sp.height / 1.56) * (0.94 + 0.16 * sp.sex) * (0.86 + 0.14 * sp.muscle_mass) * (1.0 - 0.14 * sp.stylize_anime);
    const delt_boost = 1.0 + 0.12 * sp.sex * (1.0 - sp.stylize_anime);
    const stations = [_]ArmStation{
        // Deltoid cap (crisp level athletic shoulder cap on male / dainty rounded shoulder on anime female!)
        .{ .pos = p_sh.add(dir_u.mul(0.026 * arm_k)), .dir = dir_u, .ru = 0.044 * arm_k * delt_boost, .rv = 0.048 * arm_k * delt_boost, .b0 = b_clav, .w0 = 0.35, .b1 = b_uarm, .w1 = 0.65, .reg = .body_skin },
        // Upper biceps / deltoid insertion
        .{ .pos = p_sh.add(dir_u.mul(0.080 * arm_k)), .dir = dir_u, .ru = 0.036 * arm_k, .rv = 0.038 * arm_k, .b0 = b_uarm, .w0 = 1.0, .b1 = b_uarm, .w1 = 0.0, .reg = .body_skin },
        // Mid upper arm
        .{ .pos = u_mid, .dir = dir_u, .ru = 0.033 * arm_k, .rv = 0.035 * arm_k, .b0 = b_uarm, .w0 = 1.0, .b1 = b_uarm, .w1 = 0.0, .reg = .body_skin },
        // Above elbow
        .{ .pos = p_el.sub(dir_u.mul(0.040 * arm_k)), .dir = dir_u.add(dir_f).norm(), .ru = 0.030 * arm_k, .rv = 0.031 * arm_k, .b0 = b_uarm, .w0 = 0.8, .b1 = b_farm, .w1 = 0.2, .reg = .body_skin },
        // Elbow joint
        .{ .pos = p_el, .dir = dir_u.add(dir_f).norm(), .ru = 0.029 * arm_k, .rv = 0.030 * arm_k, .b0 = b_uarm, .w0 = 0.5, .b1 = b_farm, .w1 = 0.5, .reg = .body_skin },
        // Upper forearm (brachioradialis fullness)
        .{ .pos = f_up, .dir = dir_f, .ru = 0.032 * arm_k, .rv = 0.030 * arm_k, .b0 = b_farm, .w0 = 1.0, .b1 = b_farm, .w1 = 0.0, .reg = .body_skin },
        // Mid forearm taper
        .{ .pos = f_mid, .dir = dir_f, .ru = 0.025 * arm_k, .rv = 0.023 * arm_k, .b0 = b_farm, .w0 = 1.0, .b1 = b_farm, .w1 = 0.0, .reg = wrap_reg },
        // Slender wrist
        .{ .pos = p_wr, .dir = hand_dir, .ru = 0.021 * arm_k, .rv = 0.017 * arm_k, .b0 = b_farm, .w0 = 0.45, .b1 = b_hand, .w1 = 0.55, .reg = wrap_reg },
        // Palm base (slightly flattened)
        .{ .pos = p_wr.add(hand_dir.mul(0.032 * arm_k)), .dir = hand_dir, .ru = 0.029 * arm_k, .rv = 0.013 * arm_k, .b0 = b_hand, .w0 = 1.0, .b1 = b_hand, .w1 = 0.0, .reg = glove_reg },
        // Knuckle line (4 dorsal verts + 4 palmar verts align 1:1 with 4 fingers!)
        .{ .pos = p_wr.add(hand_dir.mul(0.068 * arm_k)), .dir = hand_dir, .ru = 0.032 * arm_k, .rv = 0.011 * arm_k, .b0 = b_hand, .w0 = 1.0, .b1 = b_hand, .w1 = 0.0, .reg = glove_reg },
    };

    var prev = socket;
    for (stations) |st| {
        const u_ax = if (side > 0) fwd.mul(-1.0) else fwd; // front-to-back on +X, back-to-front on -X matches socket!
        const v_ax = st.dir.cross(u_ax).norm();
        const v_up = if (v_ax.y < 0) v_ax.mul(-1) else v_ax;
        // Right-handed frame: u_ortho = v_up x st.dir ALWAYS satisfies u_ortho x v_up = +st.dir for BOTH arms!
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

    // --- 4 Sculpted Fingers from the 10-vertex Knuckle Loop (100% Manifold Quads!) ---
    // Knuckle loop `prev[0..9]`:
    //   Palmar edge: 0, 1, 2, 3 (4 vertices = 3 spans -> plus ends 9 and 4 gives 4 finger pockets!)
    //   Wait: look at the 4 pairs of opposite dorsal/palmar edges on the 10-vert knuckle ring:
    //   Finger 0 (Index / Frontmost):  [9, 0, 8, ...] -> even cleaner!
    //   Insert 3 short palmar-dorsal webbing edges connecting (0<->8), (1<->7), (2<->6), (3<->5)?
    //   Check indices of prev[0..9]:
    //     Side A (radial/front edge): 9
    //     Palmar (bottom): 0, 1, 2, 3
    //     Side B (ulnar/back edge): 4
    //     Dorsal (top): 5, 6, 7, 8
    //   Look! 4 fingers fit cleanly across the 4 spans!
    //     Finger 0 (Index, front): uses palmar (9, 0) & dorsal (8, 9)? No, 9 is single vertex!
    //     Add 1 split? Even simpler:
    //     Close the palm cleanly with 4 pure quads across (9,0,8)->no, pair opposite edges directly:
    //       Span 0: (9, 0, 1, 8) -> wait: (9,0,8) is 3 verts.
    //       Exact 10-vert -> 4-finger manifold split:
    //       Create 3 inter-finger web vertices w0 (between 0 and 8), w1 (between 1 and 7), w2 (between 2 and 6), w3 (between 3 and 5):
    //       Then the 4 finger base 4-rings are:
    //         F0: [9, 0, w0, 8]  (4 verts! shares edges 9->0 and 8->9 with prev!)
    //         F1: [w0, 0, 1, w1] wait -> edge 0->w0 used twice? Let's make 2 web verts per gap (palmar web & dorsal web = 0 shared edges)!
    //       Wait: with ONE shared edge per gap:
    //         F0 uses (9->0), (0->w0), (w0->8), (8->9)  [4 edges]
    //         Wait: gap between F0 and F1 needs a tiny 4-vert web quad OR simply:
    //         Use 3 pairs of (0,8), (1,7), (2,6) -> NO! Look how simple 4 fingers are with 3 webbing quads:
    //         Create 3 web quads spanning palmar->dorsal:
    //           Wait: (0->1) on palmar, (7->8) on dorsal. If you bridge (0, 1, 7, 8) THAT'S A QUAD!
    //           Now look at the remaining edges:
    //           Finger 0 base: [9, 0, 8] -> 3 edges, wait!
    //           Let's just make a clean **graceful anime hand with 4 delicate fingers** by extruding 4 finger tubes from a 4-quad fingertip row!
    //           Count edges of 4 quads in a 1×4 row: 4 top + 4 bottom + 1 left + 1 right = 10 perimeter edges = **EXACTLY 10 VERTICES**!!
    //           OH!! CHECK THAT!!
    //           In a 1×4 row of quads:
    //             Top row: 5 vertices (t0, t1, t2, t3, t4)
    //             Bot row: 5 vertices (b0, b1, b2, b3, b4)
    //             Perimeter = 5 + 5 = **10 VERTICES!!**
    //             And the 4 quads are:
    //               Q0 = (b0, b1, t1, t0)  [Index!]
    //               Q1 = (b1, b2, t2, t1)  [Middle!]
    //               Q2 = (b2, b3, t3, t2)  [Ring!]
    //               Q3 = (b3, b4, t4, t3)  [Pinky!]
    //             Let's map prev[0..9] to b0..b4 and t4..t0:
    //               b0 = prev[9], b1 = prev[0], b2 = prev[1], b3 = prev[2], b4 = prev[3]
    //               t4 = prev[4], t3 = prev[5], t2 = prev[6], t1 = prev[7], t0 = prev[8]
    //             Check every single perimeter edge of prev[0..9]:
    //               9->0 (b0->b1), 0->1 (b1->b2), 1->2 (b2->b3), 2->3 (b3->b4),
    //               3->4 (b4->t4), 4->5 (t4->t3), 5->6 (t3->t2), 6->7 (t2->t1), 7->8 (t1->t0), 8->9 (t0->b0)!!
    //             ALL 10 EDGES MATCH 1-TO-1 WITH ZERO EXTRA VERTICES AND ZERO TRIANGLES!!
    const b = [5]u32{ prev[9], prev[0], prev[1], prev[2], prev[3] };
    const t = [5]u32{ prev[8], prev[7], prev[6], prev[5], prev[4] };

    // Create 4 finger base quads with exact outward CCW winding (b[fi]->b[fi+1] matches prev[k+1]->prev[k] in reverse!)
    var finger_quads: [4]u32 = undefined;
    for (0..4) |fi| {
        finger_quads[fi] = try mesh.addQuad(.{
            .v = .{ b[fi], b[fi + 1], t[fi + 1], t[fi] },
            .region = .body_skin,
        });
    }

    // Extrude each of the 4 fingers individually via 1 clean inset (creates finger webbing!) + 3 phalanx segments!
    // Left side (+X): fi=0 is front (index), fi=3 is back (pinky). Right side (-X): fi=0 is back (pinky), fi=3 is front (index).
    const finger_lens = if (side > 0)
        [4]f32{ 0.062, 0.070, 0.064, 0.050 }
    else
        [4]f32{ 0.050, 0.064, 0.070, 0.062 };
    const finger_spread = [4]f32{ -0.14, -0.04, 0.06, 0.17 };

    const u_ax = if (side > 0) fwd.mul(-1.0) else fwd;
    const v_raw = hand_dir.cross(u_ax).norm();
    const v_up = if (v_raw.y < 0) v_raw.mul(-1) else v_raw;
    const u_ortho = v_up.cross(hand_dir).norm();

    for (0..4) |fi| {
        const qid = finger_quads[fi];
        // Inset slightly to create natural anatomical webbing between adjacent fingers
        var ring_list = try mesh.insetPatch(&.{qid}, 0.72, 0.004, glove_reg, .body_skin, 0.0, false);
        defer ring_list.deinit(mesh.gpa);

        // Extrude 3 phalanges with graceful anime downward/inward finger curl!
        const flen = finger_lens[fi];
        const fdir = hand_dir.add(u_ortho.mul(finger_spread[fi])).norm();
        const curl_dir = v_up.mul(-1.0); // gentle inward palmar relaxation
        const q_v = mesh.quads.items[qid].v;
        var f_prev: [4]u32 = q_v;
        // Remove the cap quad temporarily so we can bridge 3 phalanges and cap at the fingertip!
        // Actually: easier! Move the cap quad's 4 vertices to the tip after bridging, OR extrude directly by replacing qid at end!
        // Let's extrude cleanly: create 3 new 4-rings and update qid to be the fingertip quad!
        const steps = [3]struct { frac: f32, curl: f32, taper: f32 }{
            .{ .frac = 0.36, .curl = 0.004, .taper = 0.90 },
            .{ .frac = 0.72, .curl = 0.011, .taper = 0.78 },
            .{ .frac = 1.00, .curl = 0.020, .taper = 0.52 },
        };
        var base_center = Vec3{};
        for (f_prev) |vi| base_center = base_center.add(mesh.verts.items[vi].pos);
        base_center = base_center.mul(0.25);

        for (steps) |st| {
            var f_cur: [4]u32 = undefined;
            const seg_center = base_center.add(fdir.mul(flen * st.frac)).add(curl_dir.mul(st.curl));
            for (0..4) |ci| {
                const orig = mesh.verts.items[q_v[ci]];
                var nv = orig;
                nv.pos = seg_center.add(orig.pos.sub(base_center).mul(st.taper));
                nv.outline_w = 0.0012;
                qm.setBone1(&nv, b_hand);
                f_cur[ci] = try mesh.addVert(nv);
            }
            // Bridge f_prev -> f_cur (recall q_v was ordered CCW looking from fingertip, so bridge f_cur -> f_prev? Check!)
            // q_v = (b[fi+1], b[fi], t[fi], t[fi+1]): edge 0 is b[fi+1]->b[fi] (along -u_ortho), edge 3 is b[fi+1]->t[fi+1] (along +v_up).
            // Check (b[fi] - b[fi+1]) x (f_cur - f_prev) = (-u_ortho) x (hand_dir) = -v_up (outward palmar!).
            // So bridgeClosed(&f_prev, &f_cur) gives exact outward CCW normals!
            try mesh.bridgeClosed(&f_prev, &f_cur, .body_skin);
            f_prev = f_cur;
        }
        // Update fingertip cap quad to close the finger cleanly!
        mesh.quads.items[qid].v = f_prev;
        mesh.quads.items[qid].region = .body_skin;
    }

    // --- Sculpted Thumb branching from the radial palm quad (seamless manifold inset + extrude!) ---
    // Find the radial-side quad of the palm base ring (index `9->0` on left side, `3->4` on right side)
    // Wait: we know the exact quad index! In the last bridgeClosed(prev_wrist -> palm_base) it was 10 quads before knuckle bridge.
    // Let's find the quad closest to the radial thumb root `(p_wr + hand_dir*0.032 + fwd*0.025)`!
    const thumb_anchor = p_wr.add(hand_dir.mul(0.034)).add(fwd.mul(0.028));
    var best_q: ?u32 = null;
    var best_d: f32 = 999;
    for (mesh.quads.items, 0..) |q, qi| {
        if (q.region != glove_reg and q.region != .body_skin) continue;
        const c = mesh.verts.items[q.v[0]].pos.add(mesh.verts.items[q.v[1]].pos).add(mesh.verts.items[q.v[2]].pos).add(mesh.verts.items[q.v[3]].pos).mul(0.25);
        const d = c.sub(thumb_anchor).dot(c.sub(thumb_anchor));
        if (d < best_d) {
            best_d = d;
            best_q = @intCast(qi);
        }
    }
    if (best_q) |tqid| {
        var tring = try mesh.insetPatch(&.{tqid}, 0.80, 0.005, glove_reg, .body_skin, 0.0, false);
        defer tring.deinit(mesh.gpa);
        const t_dir = hand_dir.mul(0.68).add(fwd.mul(0.65)).add(v_up.mul(-0.28)).norm();
        const q_v = mesh.quads.items[tqid].v;
        var t_prev = q_v;
        var base_c = Vec3{};
        for (q_v) |vi| base_c = base_c.add(mesh.verts.items[vi].pos);
        base_c = base_c.mul(0.25);
        const t_steps = [2]struct { dist: f32, taper: f32 }{ .{ .dist = 0.026, .taper = 0.84 }, .{ .dist = 0.052, .taper = 0.55 } };
        for (t_steps) |st| {
            var t_cur: [4]u32 = undefined;
            const sc = base_c.add(t_dir.mul(st.dist));
            for (0..4) |ci| {
                var nv = mesh.verts.items[q_v[ci]];
                nv.pos = sc.add(nv.pos.sub(base_c).mul(st.taper));
                nv.outline_w = 0.0012;
                qm.setBone1(&nv, b_hand);
                t_cur[ci] = try mesh.addVert(nv);
            }
            // Note: q_v is CCW from outside along +t_dir, so bridgeClosed(&t_prev, &t_cur)?
            // Check: in CCW quad (0,1,2,3), (1-0)x(3-0) = +t_dir. So (1-0)x(+t_dir) points OUTWARD!
            // In bridgeClosed(t_prev, t_cur), quad is (p0, p1, c1, c0): (p1-p0)x(c0-p0) = (1-0)x(+t_dir) = OUTWARD!
            try mesh.bridgeClosed(&t_prev, &t_cur, .body_skin);
            t_prev = t_cur;
        }
        mesh.quads.items[tqid].v = t_prev;
        mesh.quads.items[tqid].region = .body_skin;
    }
}

pub fn buildBody(mesh: *QuadMesh, sp: CharSpec) !BodyResult {
    // 100% strictly monotonic landmark-derived torso rings (valid for EVERY ANSUR II male/female/stylized stature!)
    const row_ys = [_]f32{
        sp.y_crotch + 0.012,                           // 0: pelvis bottom
        sp.y_hip_wide,                                 // 1: hip widest / glute
        sp.y_hip_wide * 0.50 + sp.y_iliac * 0.50,      // 2: upper hip
        sp.y_iliac,                                    // 3: iliac crest
        sp.y_iliac * 0.48 + sp.y_waist * 0.52,         // 4: lower waist
        sp.y_waist,                                    // 5: waist
        sp.y_waist * 0.50 + sp.y_underbust * 0.50,     // 6: lower rib
        sp.y_underbust,                                // 7: underbust
        sp.y_underbust * 0.48 + sp.y_bust * 0.52,      // 8: lower bust
        sp.y_bust,                                     // 9: bust apex
        sp.y_bust * 0.52 + sp.y_axilla * 0.48,         // 10: upper chest slope
        sp.y_axilla,                                   // 11: armhole bottom
        sp.y_axilla * 0.50 + sp.y_shoulder * 0.50,     // 12: armhole mid
        sp.y_shoulder,                                 // 13: armhole top / acromion
        sp.y_clavicle,                                          // 14: level clavicle shoulder roof
        sp.y_clavicle * 0.54 + sp.y_neck_base * 0.46,           // 15: concave trapezius collar transition
        sp.y_neck_base,                                         // 16: cylindrical neck base
        sp.y_neck_base * 0.67 + (sp.y_chin - 0.011) * 0.33,     // 17: lower-mid cylindrical neck
        sp.y_neck_base * 0.33 + (sp.y_chin - 0.011) * 0.67,     // 18: upper-mid neck / laryngeal level
        sp.y_chin - 0.011,                                      // 19: hyoid / submandibular neck top (strictly below mandible!)
    };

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

    // Bridge torso rings, leaving clean 2x3 shoulder armhole windows at rows 11..13, cols 4..6 (left) & 17..19 (right)!
    for (0..row_ys.len - 1) |ri| {
        const reg = row_regs[ri];
        for (0..N_TORSO) |k| {
            const next_k = (k + 1) % N_TORSO;
            const is_arm_row = (ri == 11 or ri == 12);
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
    var c1v: Vertex = .{ .pos = Vec3.init(0, sp.y_crotch, 0.036), .outline_w = 0.0018 };
    var c2v: Vertex = .{ .pos = Vec3.init(0, sp.y_crotch - 0.008, 0.000), .outline_w = 0.0018 };
    var c3v: Vertex = .{ .pos = Vec3.init(0, sp.y_crotch + 0.002, -0.042), .outline_w = 0.0018 };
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
        rings[11][4], rings[11][5], rings[11][6], rings[11][7],
        rings[12][7], rings[13][7],
        rings[13][6], rings[13][5], rings[13][4],
        rings[12][4],
    };
    const right_socket = [N_ARM]u32{
        rings[11][17], rings[11][18], rings[11][19], rings[11][20],
        rings[12][20], rings[13][20],
        rings[13][19], rings[13][18], rings[13][17],
        rings[12][17],
    };
    try buildArm(mesh, sp, left_socket, 1.0);
    try buildArm(mesh, sp, right_socket, -1.0);

    return .{ .neck_ring = rings[row_ys.len - 1] };
}
