//! First-Principles Dual-Style (Stylized Anime & Semi-Realistic Male/Female)
//! Pure-Quad Anatomical Head, Facial Planes, 3D Pinna Ears & Layered Eyes Generator.
//!
//! Round 2 Refinement:
//!   - True spherical-ovoid cranial vault & analytic ellipsoid crown cap (zero boxy temple shoulders!).
//!   - Balanced craniofacial width taper: broad cranial dome > malar cheekbones > sculpted jawline
//!     (fixes boxy cheeks on real male/female & achieves iconic anime S-curve cheek silhouette).
//!   - Deeply sculpted, Catmull-Clark-compensated facial anatomy: bold brow ridge & glabella,
//!     wrapping upper/lower eyelids hugging forward-seated 3D spherical eyeballs, planar nasal bridge +
//!     alar wings + recessed nostrils, crisp philtrum + Cupid's bow + sculpted twin-pillow lower lip +
//!     modiolus corner dimples + mentolabial sulcus.
//!   - Organic C-shaped anatomical 3D Pinna Ears seated close to the skull (~22 deg tilt, zero jug-ears!),
//!     with smooth rolled helix rim, scapha, antihelix, recessed concha bowl, tragus, and rounded lobule.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const Vec3 = math.Vec3;
const CharSpec = spec.CharSpec;
const Region = spec.Region;
const QuadMesh = qm.QuadMesh;
const Vertex = qm.Vertex;

const N: usize = 24; // matches body.N_TORSO without importing body.zig
const N_HI: usize = 48;

inline fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

inline fn smoothstep(e0: f32, e1: f32, x: f32) f32 {
    const t = std.math.clamp((x - e0) / (e1 - e0), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}

inline fn gauss(x: f32, s: f32) f32 {
    const u = x / s;
    return @exp(-0.5 * u * u);
}

/// Which 12 of the 24 azimuth edges split 1-to-3 (strictly left-right mirror symmetric: e <-> 23-e).
/// Splits front face (0..60 deg -> 12 cols = 5 deg/col) & bilateral ear zones (90..120 deg -> 6 cols = 5 deg/col).
fn isSplitEdge(e: usize) bool {
    return switch (e) {
        0, 1, 2, 3, 6, 7, 16, 17, 20, 21, 22, 23 => true,
        else => false,
    };
}

/// Builds smooth, strictly mirror-symmetric 48-column azimuth table `theta[0..47]` matching the 24->48 split map.
fn buildHiThetas() [N_HI]f32 {
    var th: [N_HI]f32 = undefined;
    var col: usize = 0;
    const step24 = std.math.tau / @as(f32, N);
    for (0..N) |e| {
        const a0 = @as(f32, @floatFromInt(e)) * step24;
        const a1 = @as(f32, @floatFromInt(e + 1)) * step24;
        if (isSplitEdge(e)) {
            th[col + 0] = a0;
            th[col + 1] = a0 + (a1 - a0) * (1.0 / 3.0);
            th[col + 2] = a0 + (a1 - a0) * (2.0 / 3.0);
            col += 3;
        } else {
            th[col] = a0;
            col += 1;
        }
    }
    std.debug.assert(col == N_HI);

    for (0..3) |_| {
        var tmp = th;
        for (10..24) |c| {
            if (c >= 14 and c <= 19) continue;
            tmp[c] = 0.25 * th[c - 1] + 0.50 * th[c] + 0.25 * th[c + 1];
        }
        for (1..24) |c| {
            tmp[N_HI - c] = std.math.tau - tmp[c];
        }
        th = tmp;
    }
    return th;
}

const ShellSample = struct {
    p: Vec3,
    uv: [2]f32,
    blush: f32,
    nose_mask: f32,
};

/// Effective sculpted crown height (rounds the tall anime egg into ref-matched spherical cranial proportions
/// while staying well clear above L1 skull vault).
inline fn effCrownY(sp: CharSpec) f32 {
    return sp.y_chin + sp.head_h * (1.0 - 0.062 * sp.stylize_anime);
}

/// Shared upper-dome ellipsoid parameters so both the main rings (`phi >= 0`) and the 6x6 crown cap
/// lie on the EXACT same analytic C2-continuous surface (ZERO flat-top or temple shoulder crease!).
const UpperDomeParams = struct {
    cy: f32,
    hh: f32,
    hw: f32,
    hd_f: f32,
    hd_b: f32,
    cz0: f32,
};

fn upperDomeParams(sp: CharSpec) UpperDomeParams {
    const st = sp.stylize_anime;
    const real_w = 1.0 - st;
    const y_crown = effCrownY(sp);
    const eff_h = y_crown - sp.y_chin;
    const cy = sp.y_chin + eff_h * 0.50;
    const hh = eff_h * 0.50;
    // Broad rounded neurocranium dome (wider than lower face so skull silhouette tapers cleanly downward!)
    const hw = sp.head_w * 0.5 * (1.0 + 0.052 * st + 0.042 * real_w);
    const hd_base = sp.head_d * 0.5 * (1.0 + 0.025 * st + 0.024 * real_w);
    return .{
        .cy = cy,
        .hh = hh,
        .hw = hw,
        .hd_f = hd_base * (0.955 * st + 0.960 * real_w),
        .hd_b = hd_base * (1.105 * st + 1.065 * real_w),
        .cz0 = 0.0055,
    };
}

/// Evaluates the base smooth craniofacial macro shell WITHOUT fine orbital/nasal/oral relief.
fn evalMacroCranium(sp: CharSpec, y_in: f32, theta: f32) struct { x: f32, y: f32, z: f32, rx: f32, rz_f: f32, rz_b: f32, lower: f32 } {
    const sx = @sin(theta);
    const cz = @cos(theta);
    const front = @max(0.0, cz);
    const back = @max(0.0, -cz);
    const side = @abs(sx);

    const st = sp.stylize_anime;
    const real_w = 1.0 - st;
    const sex = sp.sex;

    const dm = upperDomeParams(sp);
    const s_y = std.math.clamp((y_in - dm.cy) / dm.hh, -0.992, 0.995);
    const phi = std.math.asin(s_y);
    const cp = @cos(phi);

    var rx: f32 = dm.hw * cp;
    var rz_f: f32 = dm.hd_f * cp;
    var rz_b: f32 = dm.hd_b * cp;
    var y = y_in;
    var lower: f32 = 0.0;

    if (phi < 0.0) {
        lower = std.math.clamp(-phi / (std.math.pi * 0.47), 0.0, 1.0); // 0 mid-face -> 1 chin base

        // Balanced Anatomical Width Taper (Cranial Dome > Cheekbones > Sculpted Jawline -> Tapered Chin!):
        //   - Anime: soft continuous S-taper from round dome -> gentle youthful cheek -> dainty small chin!
        //   - Real Male: sleek cheekbones -> lean vertical cheek -> defined angular gonion (strictly narrower than cranium!) -> strong chin!
        //   - Real Female: graceful East Asian oval tapering smoothly from soft malar cheek into delicate petite chin!
        const anime_cheek = 0.945 + 0.055 * gauss(lower - 0.34, 0.25) - 0.045 * smoothstep(0.50, 0.92, lower);
        const anime_taper = (1.0 - (1.0 - sp.jaw_taper * 0.88) * std.math.pow(f32, lower, 1.62)) * anime_cheek;

        const jaw_w_p = std.math.clamp(sp.bone_params.jaw_width, 0.70, 1.30);
        // Subtle lateral gonial support clearing L1 mandible + L2 masseter WITHOUT puffing cheeks wider than temples!
        const malar_w = 0.955 + 0.030 * gauss(lower - 0.14, 0.20);
        const gon_support = (0.040 + 0.078 * sex) * jaw_w_p * gauss(lower - 0.60, 0.22) * smoothstep(0.60, -0.15, cz);
        const real_taper_exp: f32 = lerp(1.58, 1.92, sex);
        const real_jaw_base = std.math.clamp(lerp(0.64, 0.77, sex) * jaw_w_p, 0.54, 0.94);
        const real_taper = (1.0 - (1.0 - real_jaw_base) * std.math.pow(f32, lower, real_taper_exp)) * malar_w + gon_support;

        rx = dm.hw * std.math.pow(f32, @max(cp, 0.02), 0.92) * (anime_taper * st + real_taper * real_w);

        // Chin breadth floor (dainty soft V/oval on anime & female; sculpted defined chin on male)
        if (lower > 0.58) {
            const chin_t = (lower - 0.58) / 0.42;
            const min_chin_rx = lerp(0.0155, lerp(0.0195, 0.0265, sex), real_w) * (1.0 - 0.28 * chin_t);
            rx = @max(rx, min_chin_rx);
        }

        // Cranio-cervical invariant: lateral mastoid & posterior occipital skull base never pinch narrower than neck!
        const side_back = smoothstep(0.30, -0.22, cz);
        const min_lat_rx = sp.neck_rx * (1.05 + 0.14 * (1.0 - lower));
        rx = rx * (1.0 - side_back) + @max(rx, min_lat_rx) * side_back;

        // Forward lower-face profile (clean orthognathic E-line & crisp chin-to-throat turn!)
        const submental_tuck = smoothstep(0.84, 1.0, lower) * (1.0 - 0.34 * gauss(sx, 0.34));
        const rz_f_anime = dm.hd_f * (0.995 - 0.165 * std.math.pow(f32, lower, 1.48)) * (1.0 - 0.30 * submental_tuck) +
            sp.chin_z_bias * 0.45 * gauss(lower - 0.72, 0.24);
        const rz_f_real = dm.hd_f * (1.005 - 0.115 * std.math.pow(f32, lower, 1.65) + 0.022 * sex * gauss(lower - 0.78, 0.20)) *
            (1.0 - 0.38 * submental_tuck);
        rz_f = rz_f_anime * st + rz_f_real * real_w;

        // Posterior occipital-to-nuchal sweep
        const occ_t = smoothstep(0.18, 0.88, lower);
        const rz_b_occ = dm.hd_b * (1.0 - 0.17 * lower * lower);
        const nuchal_rz = sp.neck_rz * (1.18 + 0.16 * (1.0 - lower)) + 0.0065;
        rz_b = rz_b_occ * (1.0 - occ_t) + nuchal_rz * occ_t;

        // Gentle monotonic occipital base rise (natural high nape curve matching reference profile!)
        y += (0.015 + 0.004 * st) * std.math.pow(f32, lower, 1.30) * smoothstep(0.06, 0.84, back + side * 0.44);
    } else {
        // True Spherical-Ovoid Cranial Vault (standard smooth `cp = cos(phi)` -> silky circular dome & ceramic zebra!)
        // Subtle anatomical modulation fades strictly to 0 toward the crown pole (`cp -> 0`) so it joins the 6x6 cap C2-smoothly!
        const pole_fade = smoothstep(0.18, 0.58, cp);
        // Gentle parietal bossing posteriorly + subtle realistic temporal plane flattening laterally
        const parietal_boss = (0.032 * real_w + 0.022 * st) * @sin(phi * 2.0) * smoothstep(0.20, -0.55, cz) * pole_fade;
        const temple_flat = -0.028 * real_w * (0.70 + 0.30 * sex) * gauss(phi - 0.26, 0.24) * gauss(side - 0.86, 0.24) * smoothstep(-0.15, 0.55, cz) * pole_fade;
        rx = dm.hw * cp * (1.0 + parietal_boss + temple_flat);

        // Smooth forehead curve: subtly sloping athletic male forehead vs round vertical female/anime forehead
        const forehead_slope = -0.044 * real_w * sex * smoothstep(0.08, 0.68, phi) * pole_fade;
        const forehead_full = 0.022 * st * @sin(phi * 2.0) * pole_fade;
        rz_f = dm.hd_f * cp * (1.0 + forehead_slope + forehead_full);

        // Full rounded occipital vault slightly proud posteriorly
        const occ_round = 0.035 * @sin(phi * 2.0) * pole_fade;
        rz_b = dm.hd_b * cp * (1.0 + occ_round);
    }

    // Subtle realistic facial plane definition (fades completely at pole & on anime)
    const plane_k = 0.032 * real_w * (0.65 + 0.35 * sex) * smoothstep(-0.15, 0.65, front) * smoothstep(0.25, 0.72, cp);
    const sq_x = 1.0 + plane_k * sx * sx * cz * cz;

    const x = sx * rx * sq_x;
    const z = dm.cz0 + (if (cz >= 0) cz * rz_f else cz * rz_b);
    return .{ .x = x, .y = y, .z = z, .rx = rx, .rz_f = rz_f, .rz_b = rz_b, .lower = lower };
}

/// Evaluates the fully sculpted dual-style head surface point at vertical height `y_in` and azimuth `theta`.
fn headShellPoint(sp: CharSpec, y_in: f32, theta: f32) ShellSample {
    const mc = evalMacroCranium(sp, y_in, theta);
    var x = mc.x;
    var y = mc.y;
    var z = mc.z;

    const sx = @sin(theta);
    const cz = @cos(theta);
    const front = @max(0.0, cz);
    const side = @abs(sx);

    const st = sp.stylize_anime;
    const real_w = 1.0 - st;
    const sex = sp.sex;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);

    const y_eye = sp.yEye();
    const y_nose = sp.yNose();
    const y_mouth = sp.yMouth();
    const y_chin = sp.y_chin;
    const ew = sp.eye_half_w;
    const eh = sp.eye_half_h;
    const ax = @abs(x);
    const sgn_x: f32 = if (x >= 0) 1.0 else -1.0;

    // =========================================================================
    // 1. MALAR CHEEKBONE PLANES, BUCCAL HOLLOW & MANDIBULAR ANGLE SCULPTING
    // =========================================================================
    // Anime: iconic soft youthful lower-cheek fullness (smooth gentle S-curve, ZERO pointy outer cheek!)
    if (st > 0.01) {
        const cheek_y = lerp(y_mouth, y_nose, 0.56);
        const cheek_x = sp.eye_x + 0.010 * sc;
        const cb = sp.cheek_fullness * 0.65 * st * gauss(y - cheek_y, 0.026 * sc) * gauss(ax - cheek_x, 0.024 * sc) * smoothstep(0.35, 0.88, front);
        z += cb * 0.90;
        x += sgn_x * cb * 0.20;
    }

    // Realistic: crisp zygomatic/malar plane highlight + lean male buccal plane vs soft East Asian female apple cheek
    if (real_w > 0.01) {
        const malar_y = y_eye - 0.0185 * sc;
        const malar_x = sp.eye_x + 0.0175 * sc;
        const malar_h = (0.0056 + 0.0018 * sex) * sc * real_w *
            gauss(y - malar_y, 0.0135 * sc) * gauss(ax - malar_x, 0.0185 * sc) * smoothstep(0.25, 0.86, front);
        z += malar_h * 0.85;
        x += sgn_x * malar_h * 0.36;

        // Refined sub-malar / buccal hollow sculpting distinct cheekbone-to-jaw plane break (stronger on male!)
        const buc_y = lerp(y_mouth, y_nose, 0.30);
        const buc_x = sp.eye_x + 0.018 * sc;
        const buc_carve = (0.0014 + 0.0044 * sex) * sc * real_w *
            gauss(y - buc_y, 0.0175 * sc) * gauss(ax - buc_x, 0.0155 * sc) * smoothstep(0.20, 0.78, front);
        z -= buc_carve * 0.52;
        x -= sgn_x * buc_carve * 0.75;

        // Crisp subtle mandibular ridge along lower jawline on male vs sleek smooth oval on female
        const jaw_line_y = y_chin + lerp(0.028, 0.022, sex) * sc;
        const gon_sculpt = (0.0008 + 0.0034 * sex) * sc * real_w *
            gauss(y - jaw_line_y, 0.012 * sc) * gauss(side - 0.78, 0.22) * smoothstep(-0.25, 0.55, cz);
        x += sgn_x * gon_sculpt;
    }

    // =========================================================================
    // 2. SUPRAORBITAL BROW RIDGE, GLABELLA & WRAPPING UPPER/LOWER EYELIDS
    // =========================================================================
    const brow_y = y_eye + lerp(0.0168 - 0.0018 * sex, eh * 1.48, st) * sc;
    const brow_arch_y = brow_y + lerp(0.0042 - 0.0016 * sex, 0.0032, st) * sc * gauss(ax - (sp.eye_x + 0.006 * sc), 0.016 * sc);
    // Catmull-Clark compensated bold brow arch & glabella keystone (ref 4 male vs ref 5 female!)
    const brow_amp = lerp(lerp(0.0052, 0.0096, sex), 0.0022, st) * sc;
    const brow_w_lat = gauss(ax - (sp.eye_x + 0.001 * sc), 0.021 * sc);
    const glabella_amp = lerp(lerp(0.0026, 0.0068, sex), 0.0008, st) * sc;
    const glabella = glabella_amp * gauss(x, 0.0105 * sc) * gauss(y - (brow_y - 0.0022 * sc), 0.0095 * sc);
    const brow_ridge = brow_amp * brow_w_lat * gauss(y - brow_arch_y, lerp(0.0078, 0.0110, st) * sc);
    z += (brow_ridge + glabella) * smoothstep(0.42, 0.94, front);

    // Sculpted Orbital Socket & Tightly Wrapping Eyelids (100% aligned with `yEye()` & `eye_x`!)
    {
        const lx = ax - sp.eye_x;
        const ew_eff = ew * lerp(1.08, 1.0, st);
        const eh_eff = eh * lerp(1.16, 1.0, st);
        const u_eye = lx / @max(ew_eff, 0.006); // -1 inner canthus .. +1 outer canthus
        const eye_tilt_eff = lerp(lerp(0.11, 0.04, sex), sp.eye_tilt, st);
        const ly_tilt = (y - y_eye) - lx * eye_tilt_eff;

        const u_clamped = std.math.clamp(u_eye, -1.0, 1.0);
        const almond_env = @sqrt(@max(0.0, 1.0 - u_clamped * u_clamped));
        // Classic asymmetric almond eye contour (higher medial-center upper arch, gentle swept outer tail)
        const up_lid_y = eh_eff * (0.96 * almond_env + 0.14 * @max(0.0, 1.0 - (u_eye + 0.16) * (u_eye + 0.16)));
        const lo_lid_y = -eh_eff * (0.82 * almond_env);

        // Deep orbital concavity under brow & around medial canthus (carves authentic ref 4/5 eye-socket shadow!)
        const orb_rx = ew_eff * lerp(1.36, 1.15, st);
        const orb_ry = eh_eff * lerp(2.15, 1.28, st);
        const orb_depth = lerp(lerp(0.0084, 0.0112, sex), 0.0046, st) * sc;
        const orb_bowl = gauss(lx, orb_rx * 0.72) * gauss(ly_tilt - eh_eff * 0.22, orb_ry * 0.66) * smoothstep(0.45, 0.95, front);
        z -= orb_depth * orb_bowl;

        // Clean inner palpebral recess behind the forward-seated 3D eyeball so the FULL almond eyeball shows cleanly!
        const in_u = smoothstep(1.04, 0.72, @abs(u_eye));
        const in_v = smoothstep(up_lid_y + 0.0018 * sc, up_lid_y - 0.0016 * sc, ly_tilt) *
            smoothstep(lo_lid_y - 0.0018 * sc, lo_lid_y + 0.0016 * sc, ly_tilt);
        const pocket_mask = in_u * in_v * smoothstep(0.48, 0.94, front);
        z -= lerp(0.0095, 0.0056, st) * sc * pocket_mask;

        // Thick Sculpted Upper & Lower Eyelid Folds wrapping tightly over eyeball rim!
        const lid_u_mask = smoothstep(1.18, 0.74, @abs(u_eye)) * smoothstep(0.46, 0.94, front);
        const up_fold_y = up_lid_y + lerp(0.0030, 0.0020, st) * sc;
        const lo_fold_y = lo_lid_y - lerp(0.0030, 0.0022, st) * sc;
        const up_lid_bulge = lerp(lerp(0.0078, 0.0086, sex), 0.0016, st) * sc *
            gauss(ly_tilt - up_fold_y, lerp(0.0030, 0.0040, st) * sc) * lid_u_mask;
        const lo_lid_bulge = lerp(lerp(0.0058, 0.0054, sex), 0.0012, st) * sc *
            gauss(ly_tilt - lo_fold_y, lerp(0.0030, 0.0040, st) * sc) * lid_u_mask;

        // Crisp Supratarsal Double-Eyelid Crease & Lower Palpebral / Aegyo-sal Furrow!
        const crease_y = up_lid_y + lerp(0.0066, 0.0048, st) * sc;
        const up_crease = -lerp(0.0042, 0.0005, st) * sc * gauss(ly_tilt - crease_y, 0.0022 * sc) * lid_u_mask;
        const tear_y = lo_lid_y - lerp(0.0068, 0.0055, st) * sc;
        const lo_furrow = -lerp(0.0022, 0.0002, st) * sc * gauss(ly_tilt - tear_y, 0.0026 * sc) * lid_u_mask;

        z += up_lid_bulge + lo_lid_bulge + up_crease + lo_furrow;
    }

    // =========================================================================
    // 3. SCULPTED NOSE: NASION -> PLANAR BRIDGE -> TIP -> ALAR WINGS -> NOSTRILS
    // =========================================================================
    const nose_f = smoothstep(0.68, 0.96, front);
    const y_nasion = y_eye + lerp(0.0042, 0.0018, st) * sc;
    const y_tip = y_nose + lerp(lerp(0.0032, 0.0020, sex), sp.nose_upturn * 0.95, st) * sc;
    const y_subnasale = y_nose - lerp(0.0076, 0.0060, st) * sc;

    // Nasion depression cleanly separating glabella from nasal bridge
    const nasion_dip = -lerp(lerp(0.0044, 0.0064, sex), 0.0030, st) * sc *
        gauss(y - y_nasion, 0.0068 * sc) * gauss(x, 0.0105 * sc);

    // Sculpted Planar Nasal Bridge (crisp dorsal ridge + clean sidewalls, compensated for Catmull-Clark!)
    const bridge_t = std.math.clamp((y - y_tip) / @max(y_nasion - y_tip, 0.012), 0.0, 1.0);
    const bridge_env = smoothstep(y_subnasale + 0.0018 * sc, y_tip + 0.0015 * sc, y) *
        smoothstep(y_nasion + 0.0045 * sc, y_nasion - 0.0035 * sc, y);
    const bridge_w = lerp(lerp(0.0050, 0.0064, sex), 0.0042, st) * sc * (0.84 + 0.24 * (1.0 - bridge_t));
    const bridge_profile = lerp(1.06 - 0.38 * bridge_t, 0.94 - 0.56 * bridge_t, st) +
        0.09 * real_w * sex * @sin(bridge_t * std.math.pi);
    const bridge_h = sp.nose_protrusion * lerp(0.82, 0.54, st) * bridge_profile * bridge_env * gauss(x, bridge_w);

    // Distinct Sculpted Nasal Tip (refined button/facet on anime & female; firm defined apex on male!)
    const tip_w = lerp(lerp(0.0064, 0.0076, sex), 0.0048, st) * sc;
    const tip_h = sp.nose_protrusion * lerp(0.78, 0.80, st) *
        gauss(y - y_tip, lerp(0.0062, 0.0050, st) * sc) * gauss(x, tip_w);

    // Bilateral Sculpted Alar Wings (distinct rounded nose flares on realistic; delicate micro-hint on anime!)
    const ala_x = lerp(lerp(0.0124, 0.0146, sex), 0.0080, st) * sc;
    const ala_y = y_nose - 0.0014 * sc;
    const ala_amp = lerp(lerp(0.0115, 0.0132, sex), 0.0018, st) * sc;
    const ala_lobe = ala_amp * gauss(ax - ala_x, 0.0050 * sc) * gauss(y - ala_y, 0.0050 * sc);

    // Crisp Alar Crease carving clean separation between nostril wing and cheek/nasolabial plane
    const ala_crease = -lerp(0.0042, 0.0003, st) * sc *
        gauss(ax - (ala_x + 0.0054 * sc), 0.0032 * sc) * gauss(y - (ala_y + 0.0014 * sc), 0.0064 * sc);

    // Recessed Nostril Cavities flanking the central Columella strut!
    const nost_x = lerp(lerp(0.0072, 0.0086, sex), 0.0044, st) * sc;
    const nost_y = y_nose - 0.0056 * sc;
    const nost_dip = -lerp(lerp(0.0078, 0.0092, sex), 0.0008, st) * sc *
        gauss(ax - nost_x, 0.0030 * sc) * gauss(y - nost_y, 0.0026 * sc);
    // Central nasal columella ridge staying crisp between the two recessed nostrils
    const columella = lerp(0.0042, 0.0016, st) * sc * gauss(x, 0.0028 * sc) * gauss(y - (y_nose - 0.0042 * sc), 0.0034 * sc);

    // Subnasale undercut cleanly transitioning nasal base into philtrum
    const subnas_dip = -lerp(0.0042, 0.0034, st) * sc * gauss(y - y_subnasale, 0.0040 * sc) * gauss(x, 0.012 * sc);

    z += (nasion_dip + bridge_h + tip_h + ala_lobe + ala_crease + nost_dip + columella + subnas_dip) * nose_f;
    y += (0.0020 * st + 0.0012 * real_w * (1.0 - sex)) * sc * gauss(y - y_tip, 0.0052 * sc) * gauss(x, 0.0060 * sc) * nose_f;

    const nose_mask = std.math.clamp(
        gauss(y - y_tip, 0.0055 * sc) * gauss(x, 0.0058 * sc) * smoothstep(0.82, 0.99, front),
        0.0,
        1.0,
    );

    // =========================================================================
    // 4. PHILTRUM, FULL SCULPTED LIPS (CUPID'S BOW + ORAL SEAM + MODIOLUS) & CHIN
    // =========================================================================
    const mouth_f = smoothstep(0.64, 0.96, front);
    const mw = sp.mouth_half_w * lerp(lerp(1.24, 1.38, sex), 0.88, st);
    const lip_h_u = lerp(lerp(0.0058, 0.0054, sex), 0.0035, st) * sc;
    const lip_h_l = lerp(lerp(0.0068, 0.0064, sex), 0.0040, st) * sc;

    // Distinct Philtrum dimple + paired philtral columns running from columella down to Cupid's bow peaks!
    const y_phil = lerp(y_mouth + lip_h_u * 1.15, y_subnasale, 0.45);
    const phil_v = gauss(y - y_phil, (y_subnasale - y_mouth) * 0.36);
    const phil_dimple = -lerp(0.0040, 0.0009, st) * sc * gauss(x, 0.0036 * sc) * phil_v;
    const phil_cols = lerp(0.0028, 0.0006, st) * sc * gauss(ax - 0.0056 * sc, 0.0026 * sc) * phil_v;

    // Sculpted M-shaped Cupid's bow along upper vermilion border
    const u_lip_x = ax / @max(mw, 0.008);
    const lip_env = smoothstep(1.16, 0.08, u_lip_x * u_lip_x);
    const cupids_bow_dy = lerp(0.0026, 0.0006, st) * sc * (gauss(ax - mw * 0.28, mw * 0.19) - 0.72 * gauss(x, mw * 0.15));
    const smile_corner_dy = lerp(lerp(0.0014, -0.0005, sex), 0.0018, st) * sc * smoothstep(0.35, 1.05, u_lip_x);

    // Upper Lip (bold Catmull-Clark-compensated volume + central tubercle + tapered corners!)
    const up_y = y_mouth + lip_h_u * 0.62 + cupids_bow_dy + smile_corner_dy * 0.32;
    const up_lip_amp = lerp(lerp(0.0112, 0.0098, sex), 0.0054, st) * sc;
    const up_tubercle = 1.0 + lerp(0.28, 0.08, st) * gauss(x, mw * 0.22);
    const up_lip = up_lip_amp * up_tubercle * gauss(y - up_y, lip_h_u * 0.72) * lip_env;

    // Lower Lip (plump twin-pillow central cushions, slightly recessed relative to upper lip plane!)
    const lo_y = y_mouth - lip_h_l * 0.68 + smile_corner_dy * 0.22;
    const lo_lip_amp = lerp(lerp(0.0118, 0.0100, sex), 0.0048, st) * sc;
    const lo_pillow = 1.0 + lerp(0.22, 0.06, st) * gauss(ax - mw * 0.24, mw * 0.26);
    const lo_lip = lo_lip_amp * lo_pillow * gauss(y - lo_y, lip_h_l * 0.74) * smoothstep(1.04, 0.04, u_lip_x * u_lip_x);

    // Deeply sculpted oral fissure + crisp corner Modiolus dimples (signature clay light-catch on refs 4 & 5!)
    const seam_y = y_mouth + smile_corner_dy;
    const mouth_seam = -lerp(0.0076, 0.0024, st) * sc * gauss(y - seam_y, 0.0020 * sc) * smoothstep(1.10, 0.0, u_lip_x * u_lip_x);
    const mod_dimple = -lerp(lerp(0.0042, 0.0050, sex), 0.0005, st) * sc *
        gauss(ax - mw * 1.02, 0.0040 * sc) * gauss(y - seam_y, 0.0046 * sc);

    // Clear Mentolabial Sulcus hollow -> Forward Sculpted Chin Pad (Mental Protuberance)!
    const y_sulcus = lerp(y_chin, y_mouth, 0.56);
    const chin_dip = -lerp(lerp(0.0068, 0.0080, sex), 0.0036, st) * sc *
        gauss(y - y_sulcus, 0.0052 * sc) * gauss(x, lerp(0.017, 0.013, st) * sc);
    const y_chin_pad = y_chin + lerp(0.0110, 0.0092, st) * sc;
    const chin_w = lerp(lerp(0.0150, 0.0210, sex), 0.0130, st) * sc;
    const chin_pad = lerp(lerp(0.0086, 0.0108, sex), 0.0056, st) * sc *
        gauss(y - y_chin_pad, 0.0092 * sc) * gauss(x, chin_w);

    z += (phil_dimple + phil_cols + up_lip + lo_lip + mouth_seam + mod_dimple + chin_dip + chin_pad) * mouth_f;

    const face_u = std.math.clamp(0.5 + x / (sp.head_w * 1.06), 0.0, 1.0);
    const face_v = std.math.clamp((y - y_chin) / (sp.head_h * 0.82), 0.0, 1.0);
    const blush = st * gauss(y - (y_eye - 0.024 * sc), 0.015 * sc) * gauss(ax - (sp.eye_x + 0.005 * sc), 0.020 * sc) * smoothstep(0.42, 0.92, front);

    return .{
        .p = Vec3.init(x, y, z),
        .uv = .{ face_u, face_v },
        .blush = blush,
        .nose_mask = nose_mask,
    };
}

/// Computes exact azimuth `theta` on `evalMacroCranium` matching desired horizontal coordinate `x_target` at height `y_target`.
fn solveThetaForX(sp: CharSpec, y_target: f32, x_target: f32) f32 {
    const abs_x = @abs(x_target);
    const sgn: f32 = if (x_target >= 0) 1.0 else -1.0;
    const mc0 = evalMacroCranium(sp, y_target, 0.0);
    const rx = @max(mc0.rx, 0.02);
    const s = std.math.clamp(abs_x / rx, 0.0, 0.92);
    return sgn * std.math.asin(s);
}

/// Builds sleek, anatomically proportioned, close-fitting 3D Pinna Ears seamlessly welded to the 14-vert ear socket!
/// Smoothly maps the 14 ring vertices onto an organic question-mark (`?`) ear silhouette (NO rectangular corners
/// and NO jug-ear handles!), featuring a flush tragus root, gracefully swept ~22-deg helix arc, rolled rim thickness,
/// scapha trough, raised antihelix, deep concha acoustic bowl, and soft rounded lobule.
fn buildSculptedEar(
    mesh: *QuadMesh,
    root_ring: [14]u32,
    sp: CharSpec,
    side: f32,
) !void {
    const st = sp.stylize_anime;
    const real_w = 1.0 - st;
    const sex = sp.sex;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);

    var center = Vec3{};
    for (root_ring) |vi| center = center.add(mesh.verts.items[vi].pos);
    center = center.mul(1.0 / 14.0);
    // Anchor ear vertically between nasal base (lobule) and upper eyelid/brow tail (helix apex)
    center.y += 0.0045 * sc;

    // Natural anatomical ear frame hugging the cranium (~20 deg posterior slant, ~22 deg acoustic cup flare)
    const e_out = Vec3.init(side * 0.955, 0.04, -0.295).norm();
    const e_up = Vec3.init(side * 0.05, 0.945, -0.322).norm();
    const e_back = Vec3.init(-side * 0.29, -0.322, -0.901).norm();

    // Sleek, close-fitting proportions matching refs 1, 2, 4, 5 (zero jug-ear poke-out!)
    const ear_h = lerp(lerp(0.056, 0.061, sex), 0.046, st) * sc;
    const ear_w = lerp(lerp(0.028, 0.031, sex), 0.024, st) * sc;
    const ear_prot = lerp(lerp(0.0115, 0.0128, sex), 0.0110, st) * sc;

    // Assign each of the 14 boundary ring indices a smooth cyclic perimeter angle `alpha` around the ear contour
    // matching exact topological adjacency (0..3 bottom, 3..7 +theta, 7..10 top, 10..13 -theta)!
    // For left ear (side > 0): +theta is posterior (u_back=+1); for right ear (side < 0): +theta is anterior (u_back=-1).
    const grid_rc = [14][2]f32{
        .{ 0.0, 0.0 }, .{ 1.0 / 3.0, 0.0 }, .{ 2.0 / 3.0, 0.0 }, .{ 1.0, 0.0 },
        .{ 1.0, 0.25 }, .{ 1.0, 0.50 }, .{ 1.0, 0.75 }, .{ 1.0, 1.0 },
        .{ 2.0 / 3.0, 1.0 }, .{ 1.0 / 3.0, 1.0 }, .{ 0.0, 1.0 },
        .{ 0.0, 0.75 }, .{ 0.0, 0.50 }, .{ 0.0, 0.25 },
    };

    const EarShape = struct {
        /// Evaluates smooth organic C-shaped Pinna contour point without any square corners.
        fn eval(
            c_pos: Vec3,
            eo: Vec3,
            eb: Vec3,
            eu: Vec3,
            ew_loc: f32,
            eh_loc: f32,
            ep: f32,
            u_back_raw: f32,
            v_up_raw: f32,
            layer: usize,
            real_wt: f32,
        ) Vec3 {
            // Convert rectangle perimeter coordinate into pure unit-circle angle (100% smooth ellipse base, ZERO corners!)
            const du = u_back_raw * 2.0 - 1.0; // -1 anterior .. +1 posterior
            const dv = v_up_raw * 2.0 - 1.0;   // -1 lobule .. +1 helix top
            const ang = std.math.atan2(dv, du);
            const su = @cos(ang); // -1 anterior tragus .. +1 posterior helix rim
            const sv = @sin(ang); // -1 bottom lobule .. +1 top helix arch

            // Organic `?` ear silhouette:
            //   - Broad, smoothly arched upper helix (`sv > 0.2`)
            //   - Gently indented mid-posterior curve
            //   - Slender, rounded, softly forward-tucked lobule (`sv < -0.4`)
            const top_full = 0.86 + 0.26 * smoothstep(-0.75, 0.65, sv);
            const lobe_taper = 1.0 - 0.24 * smoothstep(-0.20, -1.0, sv);
            const post_arc = 0.16 + 0.12 * smoothstep(-0.65, 0.70, sv); // sweeps gently backward behind jaw!

            const u_coord = (su * 0.50 * top_full * lobe_taper + post_arc) * ew_loc;
            const v_coord = sv * 0.50 * eh_loc;

            // Natural close-fitting acoustic flare:
            //   Anterior edge (`su -> -1`, tragus/cheek attachment) stays completely FLUSH with cheek!
            //   Posterior/superior helix (`su -> +1`) flares gracefully outward (~11-12mm max) and curls forward!
            const post_w = smoothstep(-0.82, 0.88, su);
            const helix_w = smoothstep(-0.32, 0.58, su) * smoothstep(-0.72, 0.10, sv);
            const lobe_w = smoothstep(0.05, -0.85, sv);

            var scale_uv: f32 = 1.0;
            var out_off: f32 = 0.0;
            var back_shift: f32 = 0.0; // negative = curl forward (+Z) so anterior ear surface faces forward (+n.z)!

            switch (layer) {
                // Layer 0: Smooth wide auricular base stepping cleanly off mastoid/cheek (forms soft retroauricular sulcus)
                0 => {
                    scale_uv = 0.88;
                    out_off = ep * (0.14 + 0.42 * post_w);
                    back_shift = 0.0012 * helix_w;
                },
                // Layer 1: Full outer helix crest & rounded lobule edge
                1 => {
                    scale_uv = 1.04;
                    out_off = ep * (0.20 + 0.86 * post_w) + 0.0015 * lobe_w;
                    back_shift = 0.0020 * helix_w;
                },
                // Layer 2: Rolled helix lip curling gracefully forward & inward (gives authentic 3D tubular helix rim!)
                2 => {
                    scale_uv = 0.90;
                    out_off = ep * (0.24 + 0.78 * post_w) + 0.0016 * lobe_w;
                    back_shift = -0.0038 * (0.60 + 0.40 * real_wt) * helix_w - 0.0012 * lobe_w;
                },
                // Layer 3: Scapha furrow & raised antihelix border surrounding the recessed concha bowl
                else => {
                    scale_uv = 0.66;
                    const tragus = 0.0028 * smoothstep(-0.15, -0.92, su) * gauss(sv + 0.16, 0.44);
                    out_off = ep * (0.12 + 0.36 * post_w) + tragus;
                    back_shift = -0.0046 * helix_w - 0.0016 * (tragus / 0.0028);
                },
            }

            return c_pos
                .add(eb.mul(u_coord * scale_uv + back_shift))
                .add(eu.mul(v_coord * scale_uv))
                .add(eo.mul(out_off));
        }
    };

    var layers: [4][14]u32 = undefined;
    for (0..4) |ly| {
        for (0..14) |i| {
            const col_f = grid_rc[i][0];
            const v_up = grid_rc[i][1];
            const u_back = if (side > 0) col_f else (1.0 - col_f);

            const p_target = EarShape.eval(center, e_out, e_back, e_up, ear_w, ear_h, ear_prot, u_back, v_up, ly, real_w);
            const p_root = mesh.verts.items[root_ring[i]].pos;
            const pos = if (ly == 0) p_root.mul(0.35).add(p_target.mul(0.65)) else p_target;

            var v: Vertex = .{
                .pos = pos,
                .uv = .{ 0.5, 0.5 },
                .outline_w = if (ly == 1 or ly == 2) 0.00125 else 0.0004,
                .spec = 0.25,
            };
            qm.setBone1(&v, .head);
            layers[ly][i] = try mesh.addVert(v);
        }
    }

    try mesh.bridgeClosed(&root_ring, &layers[0], .body_skin);
    try mesh.bridgeClosed(&layers[0], &layers[1], .body_skin);
    try mesh.bridgeClosed(&layers[1], &layers[2], .body_skin);
    try mesh.bridgeClosed(&layers[2], &layers[3], .body_skin);

    // Watertight 3x4 pure-quad Concha Bowl & Antihelix cap closing `layers[3]`!
    var cap: [5][4]u32 = undefined;
    cap[0][0] = layers[3][0];
    cap[0][1] = layers[3][1];
    cap[0][2] = layers[3][2];
    cap[0][3] = layers[3][3];
    cap[1][3] = layers[3][4];
    cap[2][3] = layers[3][5];
    cap[3][3] = layers[3][6];
    cap[4][3] = layers[3][7];
    cap[4][2] = layers[3][8];
    cap[4][1] = layers[3][9];
    cap[4][0] = layers[3][10];
    cap[3][0] = layers[3][11];
    cap[2][0] = layers[3][12];
    cap[1][0] = layers[3][13];

    for (1..4) |r| {
        const vr = @as(f32, @floatFromInt(r)) / 4.0;
        for (1..3) |c| {
            const uc = @as(f32, @floatFromInt(c)) / 3.0;
            const pb = mesh.verts.items[cap[0][c]].pos;
            const pt = mesh.verts.items[cap[4][c]].pos;
            const pl = mesh.verts.items[cap[r][0]].pos;
            const pr = mesh.verts.items[cap[r][3]].pos;
            const p00 = mesh.verts.items[cap[0][0]].pos;
            const p03 = mesh.verts.items[cap[0][3]].pos;
            const p40 = mesh.verts.items[cap[4][0]].pos;
            const p43 = mesh.verts.items[cap[4][3]].pos;
            var p = pb.mul(1.0 - vr).add(pt.mul(vr)).add(pl.mul(1.0 - uc)).add(pr.mul(uc))
                .sub(p00.mul((1.0 - uc) * (1.0 - vr)).add(p03.mul(uc * (1.0 - vr))).add(p40.mul((1.0 - uc) * vr)).add(p43.mul(uc * vr)));

            const u_back = if (side > 0) uc else (1.0 - uc);
            // Recessed concha cavity anteriorly + sculpted raised antihelix arch posteriorly/superiorly!
            const concha = gauss(u_back - 0.34, 0.32) * gauss(vr - 0.42, 0.28);
            const antihelix = gauss(u_back - 0.68, 0.24) * gauss(vr - 0.62, 0.30);
            const depth = (-0.0052 * (0.72 + 0.28 * real_w) * concha + 0.0028 * (0.65 + 0.35 * real_w) * antihelix) * sc;
            p = p.add(e_out.mul(depth)).add(e_back.mul(-0.0022 * concha * sc));

            var v: Vertex = .{ .pos = p, .uv = .{ 0.5, 0.5 }, .outline_w = 0.0002, .spec = 0.15 };
            qm.setBone1(&v, .head);
            cap[r][c] = try mesh.addVert(v);
        }
    }
    for (0..4) |r| {
        for (0..3) |c| {
            _ = try mesh.addQuad(.{
                .v = .{ cap[r][c], cap[r][c + 1], cap[r + 1][c + 1], cap[r + 1][c] },
                .region = .body_skin,
            });
        }
    }
}

/// Builds dual-style 3D Eyes, Eyelashes & Eyebrows anchored to the exact sculpted orbital geometry:
///   - Stylized Anime: luminous large curved almond sclera, concave parallax iris, bold winged upper lash,
///     delicate double-lid crease, fine lower lash, graceful arched eyebrow.
///   - Realistic Male/Female: forward-seated anatomical spherical eyeball visibly hugged by sculpted
///     upper & lower eyelids (crisp clay eyelid-over-sphere wrap!), realistic iris ratio, subtle lashes & sculpted brows.
fn buildEyeAndBrow(mesh: *QuadMesh, sp: CharSpec, side: f32) !void {
    const st = sp.stylize_anime;
    const real_w = 1.0 - st;
    const sex = sp.sex;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);

    const cx = side * sp.eye_x;
    const cy = sp.yEye();
    const ew = sp.eye_half_w * lerp(1.08, 1.0, st);
    const eh = sp.eye_half_h * lerp(1.16, 1.0, st);
    const tilt = lerp(lerp(0.11, 0.04, sex), sp.eye_tilt, st);

    // Exact surface Z at eye center from macro cranium -> seat eyeball snugly right behind upper/lower lid rims!
    const eye_theta = solveThetaForX(sp, cy, cx);
    const macro_z = evalMacroCranium(sp, cy, eye_theta).z;
    const eye_z = macro_z - lerp(lerp(0.0050, 0.0068, sex), 0.0042, st) * sc;

    // 1. Curved Spherical Sclera (full rounded ocular globe under wrapping realistic lids / smooth almond on anime!)
    const NU: usize = 8;
    const NV: usize = 6;
    var sgrid: [NV + 1][NU + 1]u32 = undefined;
    const s_w = ew * lerp(1.06, 0.96, st);
    const s_h = eh * lerp(1.30, 0.90, st);
    const curv_x = lerp(0.0082, 0.0110, st) * sc;
    const curv_y = lerp(0.0058, 0.0044, st) * sc;

    for (0..NV + 1) |j| {
        const fv = @as(f32, @floatFromInt(j)) / @as(f32, NV);
        const ny = fv * 2.0 - 1.0;
        for (0..NU + 1) |i| {
            const fu = @as(f32, @floatFromInt(i)) / @as(f32, NU);
            const nx = fu * 2.0 - 1.0;
            const almond_h = @sqrt(@max(0.05, 1.0 - lerp(0.66, 0.88, st) * nx * nx));
            const lx = nx * s_w;
            const ly = ny * s_h * almond_h;
            const z_dome = eye_z - curv_x * (nx * nx) - curv_y * (ny * ny);
            const y_tilt = ly + (lx * side) * tilt;
            var v: Vertex = .{
                .pos = Vec3.init(cx + lx, cy + y_tilt, z_dome),
                .uv = .{ fu, fv },
                .outline_w = 0.0,
                .spec = 0.28,
            };
            qm.setBone1(&v, .head);
            sgrid[j][i] = try mesh.addVert(v);
        }
    }
    for (0..NV) |j| {
        for (0..NU) |i| {
            _ = try mesh.addQuad(.{
                .v = .{ sgrid[j][i], sgrid[j][i + 1], sgrid[j + 1][i + 1], sgrid[j + 1][i] },
                .region = .eye_sclera,
            });
        }
    }

    // 2. Sculpted Iris (natural human cornea proportion on realistic; large expressive jewel bowl on anime!)
    const iris_rx = ew * lerp(0.36, 0.69, st);
    const iris_ry = lerp(iris_rx * 1.02, eh * 0.96, st);
    const iris_cx = cx - side * (0.0008 * st);
    const iris_cy = cy + eh * lerp(0.06, 0.05, st);
    const INU: usize = 8;
    const INV: usize = 8;
    var igrid: [INV + 1][INU + 1]u32 = undefined;
    for (0..INV + 1) |j| {
        const fv = @as(f32, @floatFromInt(j)) / @as(f32, INV);
        const ny = fv * 2.0 - 1.0;
        for (0..INU + 1) |i| {
            const fu = @as(f32, @floatFromInt(i)) / @as(f32, INU);
            const nx = fu * 2.0 - 1.0;
            const dx = nx * @sqrt(@max(0.0, 1.0 - 0.5 * ny * ny));
            const dy = ny * @sqrt(@max(0.0, 1.0 - 0.5 * nx * nx));
            const r2 = dx * dx + dy * dy;
            const lx = dx * iris_rx;
            const ly = dy * iris_ry;
            const u_n = lx / @max(s_w, 0.005);
            const v_n = ly / @max(s_h, 0.004);
            const rim_z = eye_z + lerp(0.0007, 0.0018, st) * sc - curv_x * (u_n * u_n) - curv_y * (v_n * v_n);
            const depth_mod = lerp(0.0007, -0.0015, st) * sc * @max(0.0, 1.0 - r2);
            var v: Vertex = .{
                .pos = Vec3.init(iris_cx + lx, iris_cy + ly + (lx * side) * tilt * 0.5, rim_z + depth_mod),
                .uv = .{ 0.5 + dx * 0.48, 0.5 - dy * 0.48 },
                .outline_w = 0.0,
                .spec = 0.9,
            };
            qm.setBone1(&v, .head);
            igrid[j][i] = try mesh.addVert(v);
        }
    }
    for (0..INV) |j| {
        for (0..INU) |i| {
            _ = try mesh.addQuad(.{
                .v = .{ igrid[j][i], igrid[j][i + 1], igrid[j + 1][i + 1], igrid[j + 1][i] },
                .region = .eye_iris,
            });
        }
    }

    // 3. Upper Eyelash Ribbon (bold Genshin cat-eye wing on anime; crisp natural lash root hugging upper lid on realistic!)
    const NL: usize = 12;
    var lash_lo: [NL + 1]u32 = undefined;
    var lash_hi: [NL + 1]u32 = undefined;
    for (0..NL + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, NL);
        const s_pos = lerp(-0.92 + t * 1.92, -0.98 + t * 2.16, st);
        const lx = side * s_pos * ew;
        const arch = @sin(std.math.clamp(t / lerp(0.98, 0.90, st), 0.0, 1.0) * std.math.pi);
        const wing_lift = smoothstep(0.76, 1.0, t) * (0.0036 * st + 0.0010 * real_w * (1.0 - sex)) * sc;
        const y_base = cy + eh * (lerp(0.04, 0.04, st) + lerp(0.86, 0.78, st) * std.math.pow(f32, @max(arch, 0.0), 0.65)) + wing_lift + (lx * side) * tilt;
        const thick_real = (0.00055 + 0.00125 * (1.0 - 0.35 * sex) * @sin(t * std.math.pi)) * sc;
        const thick_anime = (0.0016 + 0.0048 * @sin(t * std.math.pi) * (0.65 + 0.55 * t)) * sc;
        const thick = lerp(thick_real, thick_anime, st);
        const z_arc = eye_z + lerp(0.0018, 0.0040, st) * sc - curv_x * 1.04 * (s_pos * s_pos);

        var v0: Vertex = .{ .pos = Vec3.init(cx + lx, y_base - thick * 0.45, z_arc + 0.0004), .outline_w = 0.0002 * st };
        var v1: Vertex = .{ .pos = Vec3.init(cx + lx, y_base + thick * 0.65, z_arc + lerp(0.0012, 0.0026, st) * sc), .outline_w = 0.0003 * st };
        qm.setBone1(&v0, .head);
        qm.setBone1(&v1, .head);
        lash_lo[i] = try mesh.addVert(v0);
        lash_hi[i] = try mesh.addVert(v1);
    }
    if (side > 0) {
        try mesh.bridgeOpen(&lash_lo, &lash_hi, .eyelash);
    } else {
        var rl: [NL + 1]u32 = undefined;
        var rh: [NL + 1]u32 = undefined;
        for (0..NL + 1) |i| {
            rl[i] = lash_lo[NL - i];
            rh[i] = lash_hi[NL - i];
        }
        try mesh.bridgeOpen(&rl, &rh, .eyelash);
    }

    // Double-Eyelid Crease Line (anime style only — realistic presets already have sculpted 3D skin creases!)
    if (st > 0.25) {
        const NC: usize = 8;
        var cr_lo: [NC + 1]u32 = undefined;
        var cr_hi: [NC + 1]u32 = undefined;
        for (0..NC + 1) |i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, NC);
            const s_pos = -0.78 + t * 1.62;
            const lx = side * s_pos * ew;
            const arch = @sin(t * std.math.pi);
            const y_c = cy + eh * (0.58 + 0.56 * arch) + 0.0022 * sc + (lx * side) * tilt;
            const th_c = solveThetaForX(sp, y_c, cx + lx);
            const z_c = headShellPoint(sp, y_c, th_c).p.z + 0.0008 * sc;
            const th = (0.00038 + 0.00042 * arch) * smoothstep(0.25, 0.70, st) * sc;
            var v0: Vertex = .{ .pos = Vec3.init(cx + lx, y_c - th, z_c), .outline_w = 0.0 };
            var v1: Vertex = .{ .pos = Vec3.init(cx + lx, y_c + th, z_c + 0.0002), .outline_w = 0.0 };
            qm.setBone1(&v0, .head);
            qm.setBone1(&v1, .head);
            cr_lo[i] = try mesh.addVert(v0);
            cr_hi[i] = try mesh.addVert(v1);
        }
        if (side > 0) {
            try mesh.bridgeOpen(&cr_lo, &cr_hi, .eyebrow);
        } else {
            var rl: [NC + 1]u32 = undefined;
            var rh: [NC + 1]u32 = undefined;
            for (0..NC + 1) |i| {
                rl[i] = cr_lo[NC - i];
                rh[i] = cr_hi[NC - i];
            }
            try mesh.bridgeOpen(&rl, &rh, .eyebrow);
        }
    }

    // Subtle lower lash accent
    {
        const NLL: usize = 6;
        var ll_lo: [NLL + 1]u32 = undefined;
        var ll_hi: [NLL + 1]u32 = undefined;
        for (0..NLL + 1) |i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, NLL);
            const s_pos = -0.60 + t * 1.50;
            const lx = side * s_pos * ew;
            const dip = @sin(t * std.math.pi);
            const y_base = cy - eh * (0.46 + 0.34 * dip) + (lx * side) * tilt * 0.7;
            const thick = lerp(0.00040 * (1.0 - 0.35 * sex), 0.0007 + 0.0008 * dip, st) * sc;
            const z_arc = eye_z + lerp(0.0012, 0.0032, st) * sc - curv_x * (s_pos * s_pos);
            var v0: Vertex = .{ .pos = Vec3.init(cx + lx, y_base - thick, z_arc), .outline_w = 0.0 };
            var v1: Vertex = .{ .pos = Vec3.init(cx + lx, y_base + thick * 0.35, z_arc + 0.0003), .outline_w = 0.0 };
            qm.setBone1(&v0, .head);
            qm.setBone1(&v1, .head);
            ll_lo[i] = try mesh.addVert(v0);
            ll_hi[i] = try mesh.addVert(v1);
        }
        if (side > 0) {
            try mesh.bridgeOpen(&ll_lo, &ll_hi, .eyelash);
        } else {
            var rl: [NLL + 1]u32 = undefined;
            var rh: [NLL + 1]u32 = undefined;
            for (0..NLL + 1) |i| {
                rl[i] = ll_lo[NLL - i];
                rh[i] = ll_hi[NLL - i];
            }
            try mesh.bridgeOpen(&rl, &rh, .eyelash);
        }
    }

    // 4. Sculpted Eyebrow anchored directly onto `headShellPoint`
    const NB: usize = 8;
    var br_lo: [NB + 1]u32 = undefined;
    var br_hi: [NB + 1]u32 = undefined;
    for (0..NB + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, NB);
        const s_pos = lerp(-1.10 + t * 2.42, -0.88 + t * 1.92, st);
        const lx = side * s_pos * (ew * lerp(0.98, 1.04, st));
        const arch_real = lerp(0.0054 * @sin(t * std.math.pi) + 0.0018 * t, 0.0020 * @sin(t * std.math.pi) + 0.0016 * t, sex) * sc;
        const arch_anime = (0.0052 * @sin(t * std.math.pi) - 0.0016 * t) * sc;
        const y_b = cy + lerp((0.0148 - 0.0020 * sex) * sc, eh * 1.72, st) + lerp(arch_real, arch_anime, st);

        const thick_real = lerp(0.0011 + 0.0017 * (1.0 - 0.55 * t), 0.0018 + 0.0028 * (1.0 - 0.42 * t), sex) * @sin(@min(t * 1.06 + 0.08, 1.0) * std.math.pi) * sc;
        const thick_anime = (0.00085 + 0.00135 * (1.0 - 0.50 * t) * @sin(@min(t * 1.08 + 0.08, 1.0) * std.math.pi)) * sc;
        const thick = lerp(thick_real, thick_anime, st);

        const bx = cx + lx;
        const b_th = solveThetaForX(sp, y_b, bx);
        const z_b = headShellPoint(sp, y_b, b_th).p.z + lerp(0.0009, 0.0014, st) * sc;
        var v0: Vertex = .{ .pos = Vec3.init(bx, y_b - thick * 0.5, z_b), .outline_w = 0.0 };
        var v1: Vertex = .{ .pos = Vec3.init(bx, y_b + thick * 0.5, z_b + 0.0004), .outline_w = 0.0 };
        qm.setBone1(&v0, .head);
        qm.setBone1(&v1, .head);
        br_lo[i] = try mesh.addVert(v0);
        br_hi[i] = try mesh.addVert(v1);
    }
    if (side > 0) {
        try mesh.bridgeOpen(&br_lo, &br_hi, .eyebrow);
    } else {
        var rl: [NB + 1]u32 = undefined;
        var rh: [NB + 1]u32 = undefined;
        for (0..NB + 1) |i| {
            rl[i] = br_lo[NB - i];
            rh[i] = br_hi[NB - i];
        }
        try mesh.bridgeOpen(&rl, &rh, .eyebrow);
    }
}

/// Adds style-appropriate oral accent (delicate anime smile & nose-tip accent vs recessed realistic oral crease).
fn buildOralAccent(mesh: *QuadMesh, sp: CharSpec) !void {
    const st = sp.stylize_anime;
    const sex = sp.sex;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);

    const NS: usize = 10;
    const my = sp.yMouth();
    const mw = sp.mouth_half_w * lerp(lerp(1.16, 1.28, sex), 0.90, st);
    var lo: [NS + 1]u32 = undefined;
    var hi: [NS + 1]u32 = undefined;

    for (0..NS + 1) |i| {
        const s = (@as(f32, @floatFromInt(i)) / @as(f32, NS)) * 2.0 - 1.0;
        const x = s * mw;
        const smile_y = if (st > 0.30)
            my + (0.0024 * s * s - 0.0004 * (1.0 - s * s)) * sc
        else
            my + lerp(0.0012, -0.0004, sex) * s * s * sc;
        const th_m = solveThetaForX(sp, smile_y, x);
        const z = headShellPoint(sp, smile_y, th_m).p.z + lerp(0.0008, 0.0014, st) * sc;
        const th = lerp(0.00036 + 0.00054 * (1.0 - s * s), 0.00042 + 0.00078 * (1.0 - s * s), st) * sc;
        var v0: Vertex = .{ .pos = Vec3.init(x, smile_y - th, z), .outline_w = 0.0, .spec = 0.3 };
        var v1: Vertex = .{ .pos = Vec3.init(x, smile_y + th * 0.85, z + 0.0002), .outline_w = 0.0, .spec = 0.3 };
        qm.setBone1(&v0, .head);
        qm.setBone1(&v1, .head);
        lo[i] = try mesh.addVert(v0);
        hi[i] = try mesh.addVert(v1);
    }
    try mesh.bridgeOpen(&lo, &hi, .lip);

    if (st > 0.40) {
        const ny = sp.yNose() + sp.nose_upturn * 0.45;
        const nz = headShellPoint(sp, ny, 0.0).p.z + 0.0008 * sc;
        const k = smoothstep(0.40, 0.80, st) * sc;
        var n0: Vertex = .{ .pos = Vec3.init(-0.0011 * k, ny - 0.0013 * k, nz - 0.0003 * k), .outline_w = 0.0, .spec = 0.0 };
        var n1: Vertex = .{ .pos = Vec3.init(0.0011 * k, ny - 0.0013 * k, nz - 0.0003 * k), .outline_w = 0.0, .spec = 0.0 };
        var n2: Vertex = .{ .pos = Vec3.init(0.0007 * k, ny + 0.0018 * k, nz + 0.0003 * k), .outline_w = 0.0, .spec = 0.0 };
        var n3: Vertex = .{ .pos = Vec3.init(-0.0007 * k, ny + 0.0018 * k, nz + 0.0003 * k), .outline_w = 0.0, .spec = 0.0 };
        qm.setBone1(&n0, .head);
        qm.setBone1(&n1, .head);
        qm.setBone1(&n2, .head);
        qm.setBone1(&n3, .head);
        const ni0 = try mesh.addVert(n0);
        const ni1 = try mesh.addVert(n1);
        const ni2 = try mesh.addVert(n2);
        const ni3 = try mesh.addVert(n3);
        _ = try mesh.addQuad(.{ .v = .{ ni0, ni1, ni2, ni3 }, .region = .lip });
    }
}

/// Computes strictly monotonic anatomical ring heights (20 rings from jaw base to upper crown ring).
fn buildAnatomicalRowYs(sp: CharSpec) [20]f32 {
    const st = sp.stylize_anime;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);

    const y_chin = sp.y_chin;
    const y_mouth = sp.yMouth();
    const y_nose = sp.yNose();
    const y_eye = sp.yEye();
    const y_crown = effCrownY(sp);

    const lip_h = lerp(0.0060, 0.0038, st) * sc;
    const eh = @max(sp.eye_half_h * lerp(1.16, 1.0, st), 0.0072 * sc);
    const y_brow = y_eye + lerp(0.0168, eh * 1.48, st) * sc;

    var ys = [20]f32{
        y_chin + 0.0035 * sc,                                   // 0: jaw base (24-vert ring)
        lerp(y_chin, y_mouth, 0.28),                            // 1: chin pad (48-vert ring start)
        lerp(y_chin, y_mouth, 0.56),                            // 2: mentolabial sulcus
        y_mouth - lip_h * 1.06,                                 // 3: lower lip base
        y_mouth - lip_h * 0.48,                                 // 4: lower lip crest
        y_mouth,                                                // 5: oral fissure
        y_mouth + lip_h * 0.52,                                 // 6: upper lip / Cupid's bow
        lerp(y_mouth + lip_h * 1.08, y_nose - 0.005 * sc, 0.50),// 7: philtrum mid
        y_nose - 0.0058 * sc,                                   // 8: subnasale / nostrils / ear lobule base
        y_nose + 0.0022 * sc,                                   // 9: nasal tip & alar wings
        lerp(y_nose + 0.003 * sc, y_eye - eh * 1.25, 0.52),     // 10: mid nasal bridge & malar cheek
        y_eye - eh * 1.28,                                      // 11: infraorbital / lower lid fold
        y_eye - eh * 0.65,                                      // 12: lower eyelid margin
        y_eye,                                                  // 13: eye center / ear upper-mid
        y_eye + eh * 0.72,                                      // 14: upper eyelid margin / ear helix top
        @min(y_brow - 0.0028 * sc, y_eye + eh * 1.32),          // 15: supratarsal crease
        y_brow,                                                 // 16: supraorbital brow arch
        lerp(y_brow, y_crown, 0.28),                            // 17: lower forehead
        lerp(y_brow, y_crown, 0.56),                            // 18: upper forehead (last 48-vert ring)
        lerp(y_brow, y_crown, 0.80),                            // 19: crown skirt (24-vert ring -> analytic 6x6 cap)
    };

    for (1..ys.len) |i| {
        const min_step: f32 = if (i >= 3 and i <= 6) 0.0022 * sc else 0.0034 * sc;
        if (ys[i] < ys[i - 1] + min_step) ys[i] = ys[i - 1] + min_step;
    }
    const max_r19 = y_crown - 0.013 * sc;
    if (ys[19] > max_r19) ys[19] = max_r19;
    return ys;
}

fn headOutlineW(theta: f32, is_lower: bool) f32 {
    const cz = @cos(theta);
    const sx = @sin(theta);
    const prof_mid = gauss(sx, 0.16) * @max(0.0, cz);
    const ant_groove = if (is_lower) smoothstep(-0.05, 0.40, cz) * (1.0 - prof_mid) else 0.0;
    return if (is_lower or @abs(sx) > 0.62 or cz < 0.0)
        (0.00140 * (1.0 - ant_groove) + 0.00016 * ant_groove)
    else
        0.00028;
}

pub fn buildHead(mesh: *QuadMesh, sp: CharSpec, neck_ring: [N]u32) !void {
    const row_ys = buildAnatomicalRowYs(sp);
    const th_hi = buildHiThetas();
    const step24 = std.math.tau / @as(f32, N);
    const st = sp.stylize_anime;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);

    // =========================================================================
    // 1. RING 0 (24 verts: Jawline / Occipital Base) & SUBMENTAL FLOOR RING (24 verts)
    // =========================================================================
    var ring0: [N]u32 = undefined;
    for (0..N) |k| {
        const theta = @as(f32, @floatFromInt(k)) * step24;
        const cz = @cos(theta);
        const hp = headShellPoint(sp, row_ys[0], theta);
        var pos = hp.p;

        const np = mesh.verts.items[neck_ring[k]].pos;
        const p1_y = headShellPoint(sp, row_ys[1], theta).p.y;

        const side_back = smoothstep(0.48, -0.28, cz);
        const blend_w = side_back * (0.34 + 0.10 * (1.0 - st));
        pos = pos.mul(1.0 - blend_w).add(np.mul(blend_w));

        const lo_y = @min(np.y + 0.0045 * sc, p1_y - 0.0048 * sc);
        const hi_y = @max(lo_y + 0.0012 * sc, p1_y - 0.0036 * sc);
        pos.y = std.math.clamp(pos.y, lo_y, hi_y);

        var v: Vertex = .{
            .pos = pos,
            .uv = hp.uv,
            .outline_w = headOutlineW(theta, true),
            .spec = hp.nose_mask,
            .extra = hp.blush,
        };
        qm.setBone1(&v, .head);
        ring0[k] = try mesh.addVert(v);
    }

    var submental_ring: [N]u32 = undefined;
    for (0..N) |k| {
        const theta = @as(f32, @floatFromInt(k)) * step24;
        const cz = @cos(theta);
        const front = @max(0.0, cz);
        const np = mesh.verts.items[neck_ring[k]].pos;
        const jp = mesh.verts.items[ring0[k]].pos;

        const t_rad: f32 = 0.44 + 0.06 * front;
        const t_y: f32 = 0.54 + 0.28 * front;
        const spos = Vec3.init(
            np.x + (jp.x - np.x) * t_rad,
            np.y + (jp.y - np.y) * t_y + (0.0016 + 0.0014 * st) * sc * front,
            np.z + (jp.z - np.z) * t_rad,
        );

        const sx_s = @sin(theta);
        const prof_mid_s = gauss(sx_s, 0.16) * front;
        const ant_groove_s = smoothstep(-0.05, 0.40, cz) * (1.0 - prof_mid_s);
        const sub_out = (0.00140 * (1.0 - prof_mid_s) + 0.00078 * prof_mid_s) * (1.0 - ant_groove_s) + 0.00016 * ant_groove_s;

        var sv: Vertex = .{
            .pos = spos,
            .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, N), spos.y / sp.height },
            .outline_w = sub_out,
            .spec = 0.0,
            .extra = 0.0,
        };
        qm.setBone2(&sv, .neck, 0.48, .head, 0.52);
        submental_ring[k] = try mesh.addVert(sv);
    }
    try mesh.bridgeClosed(&neck_ring, &submental_ring, .body_skin);
    try mesh.bridgeClosed(&submental_ring, &ring0, .body_skin);

    // =========================================================================
    // 2. HIGH-DENSITY 48-COL CRANIOFACIAL RINGS (rows 1..18 -> 18 rings)
    // =========================================================================
    const N_HI_ROWS: usize = 18;
    var hi_rings: [N_HI_ROWS][N_HI]u32 = undefined;
    for (0..N_HI_ROWS) |hi_r| {
        const ry = row_ys[hi_r + 1];
        const is_low = (hi_r <= 1);
        for (0..N_HI) |c| {
            const theta = th_hi[c];
            const hp = headShellPoint(sp, ry, theta);
            var v: Vertex = .{
                .pos = hp.p,
                .uv = hp.uv,
                .outline_w = headOutlineW(theta, is_low),
                .spec = hp.nose_mask,
                .extra = hp.blush,
            };
            qm.setBone1(&v, .head);
            hi_rings[hi_r][c] = try mesh.addVert(v);
        }
    }

    // =========================================================================
    // 3. WATER-TIGHT PURE-QUAD 24 -> 48 STEP-UP TRANSITION (ring0 -> hi_rings[0])
    // =========================================================================
    {
        var col: usize = 0;
        for (0..N) |e| {
            const b0 = ring0[e];
            const b1 = ring0[(e + 1) % N];
            const theta_mid = (@as(f32, @floatFromInt(e)) + 0.5) * step24;
            const reg: Region = if (st > 0.35 and @cos(theta_mid) > 0.25) .face_skin else .body_skin;

            if (isSplitEdge(e)) {
                const t0 = hi_rings[0][col];
                const t1 = hi_rings[0][(col + 1) % N_HI];
                const t2 = hi_rings[0][(col + 2) % N_HI];
                const t3 = hi_rings[0][(col + 3) % N_HI];

                const pb0 = mesh.verts.items[b0].pos;
                const pb1 = mesh.verts.items[b1].pos;
                const pt1 = mesh.verts.items[t1].pos;
                const pt2 = mesh.verts.items[t2].pos;

                const th1 = th_hi[(col + 1) % N_HI];
                const th2 = th_hi[(col + 2) % N_HI];
                const y_mid = 0.5 * (row_ys[0] + row_ys[1]);
                const hm1 = headShellPoint(sp, y_mid, th1);
                const hm2 = headShellPoint(sp, y_mid, th2);

                var vm1: Vertex = .{
                    .pos = pb0.mul(0.32).add(pb1.mul(0.16)).add(pt1.mul(0.34)).add(hm1.p.mul(0.18)),
                    .uv = hm1.uv,
                    .outline_w = headOutlineW(th1, true),
                    .spec = 0.0,
                    .extra = hm1.blush,
                };
                var vm2: Vertex = .{
                    .pos = pb1.mul(0.32).add(pb0.mul(0.16)).add(pt2.mul(0.34)).add(hm2.p.mul(0.18)),
                    .uv = hm2.uv,
                    .outline_w = headOutlineW(th2, true),
                    .spec = 0.0,
                    .extra = hm2.blush,
                };
                qm.setBone1(&vm1, .head);
                qm.setBone1(&vm2, .head);
                const m1 = try mesh.addVert(vm1);
                const m2 = try mesh.addVert(vm2);

                _ = try mesh.addQuad(.{ .v = .{ b0, b1, m2, m1 }, .region = reg });
                _ = try mesh.addQuad(.{ .v = .{ b0, m1, t1, t0 }, .region = reg });
                _ = try mesh.addQuad(.{ .v = .{ m1, m2, t2, t1 }, .region = reg });
                _ = try mesh.addQuad(.{ .v = .{ m2, b1, t3, t2 }, .region = reg });
                col += 3;
            } else {
                const t0 = hi_rings[0][col];
                const t1 = hi_rings[0][(col + 1) % N_HI];
                _ = try mesh.addQuad(.{ .v = .{ b0, b1, t1, t0 }, .region = reg });
                col += 1;
            }
        }
        std.debug.assert(col == N_HI);
    }

    // =========================================================================
    // 4. MAIN 48-COL HEAD SURFACE QUADS (with 3x4 bilateral ear sockets!)
    // =========================================================================
    const EAR_R0: usize = 7;  // row_ys[8] (subnasale / ear lobule base)
    const EAR_R1: usize = 11; // row_ys[12] (eye/upper ear root -> helix extends to brow!)
    const L_EAR_C0: usize = 14;
    const L_EAR_C1: usize = 17;
    const R_EAR_C0: usize = 31;
    const R_EAR_C1: usize = 34;

    for (0..N_HI_ROWS - 1) |hi_r| {
        for (0..N_HI) |c| {
            const nc = (c + 1) % N_HI;
            const in_ear_r = (hi_r >= EAR_R0 and hi_r < EAR_R1);
            const is_left_ear = in_ear_r and (c >= L_EAR_C0 and c < L_EAR_C1);
            const is_right_ear = in_ear_r and (c >= R_EAR_C0 and c < R_EAR_C1);
            if (is_left_ear or is_right_ear) continue;

            const th_mid = 0.5 * (th_hi[c] + (if (nc == 0) std.math.tau else th_hi[nc]));
            const reg: Region = if (st > 0.35)
                (if (@cos(th_mid) > -0.10 and hi_r <= 15) Region.face_skin else Region.body_skin)
            else
                Region.body_skin;

            _ = try mesh.addQuad(.{
                .v = .{ hi_rings[hi_r][c], hi_rings[hi_r][nc], hi_rings[hi_r + 1][nc], hi_rings[hi_r + 1][c] },
                .region = reg,
            });
        }
    }

    for ([2]struct { c0: usize, side: f32 }{
        .{ .c0 = L_EAR_C0, .side = 1.0 },
        .{ .c0 = R_EAR_C0, .side = -1.0 },
    }) |es| {
        const c0 = es.c0;
        const c1 = c0 + 1;
        const c2 = c0 + 2;
        const c3 = c0 + 3;
        const ear_root = [14]u32{
            hi_rings[EAR_R0][c0],     hi_rings[EAR_R0][c1],     hi_rings[EAR_R0][c2],     hi_rings[EAR_R0][c3],
            hi_rings[EAR_R0 + 1][c3], hi_rings[EAR_R0 + 2][c3], hi_rings[EAR_R0 + 3][c3], hi_rings[EAR_R1][c3],
            hi_rings[EAR_R1][c2],     hi_rings[EAR_R1][c1],     hi_rings[EAR_R1][c0],
            hi_rings[EAR_R0 + 3][c0], hi_rings[EAR_R0 + 2][c0], hi_rings[EAR_R0 + 1][c0],
        };
        try buildSculptedEar(mesh, ear_root, sp, es.side);
    }

    // =========================================================================
    // 5. WATER-TIGHT PURE-QUAD 48 -> 24 STEP-DOWN (hi_rings[17] -> top_ring[24])
    // =========================================================================
    var top_ring: [N]u32 = undefined;
    for (0..N) |k| {
        const theta = @as(f32, @floatFromInt(k)) * step24;
        const hp = headShellPoint(sp, row_ys[19], theta);
        var v: Vertex = .{
            .pos = hp.p,
            .uv = hp.uv,
            .outline_w = 0.00145,
            .spec = 0.0,
            .extra = 0.0,
        };
        qm.setBone1(&v, .head);
        top_ring[k] = try mesh.addVert(v);
    }

    {
        var col: usize = 0;
        for (0..N) |e| {
            const t0 = top_ring[e];
            const t1 = top_ring[(e + 1) % N];

            if (isSplitEdge(e)) {
                const b0 = hi_rings[N_HI_ROWS - 1][col];
                const b1 = hi_rings[N_HI_ROWS - 1][(col + 1) % N_HI];
                const b2 = hi_rings[N_HI_ROWS - 1][(col + 2) % N_HI];
                const b3 = hi_rings[N_HI_ROWS - 1][(col + 3) % N_HI];

                const pb1 = mesh.verts.items[b1].pos;
                const pb2 = mesh.verts.items[b2].pos;
                const pt0 = mesh.verts.items[t0].pos;
                const pt1 = mesh.verts.items[t1].pos;

                const th1 = th_hi[(col + 1) % N_HI];
                const th2 = th_hi[(col + 2) % N_HI];
                const y_mid = 0.5 * (row_ys[18] + row_ys[19]);
                const hm1 = headShellPoint(sp, y_mid, th1);
                const hm2 = headShellPoint(sp, y_mid, th2);

                var vm1: Vertex = .{
                    .pos = pb1.mul(0.30).add(pt0.mul(0.30)).add(pt1.mul(0.12)).add(hm1.p.mul(0.28)),
                    .uv = hm1.uv,
                    .outline_w = 0.00135,
                };
                var vm2: Vertex = .{
                    .pos = pb2.mul(0.30).add(pt1.mul(0.30)).add(pt0.mul(0.12)).add(hm2.p.mul(0.28)),
                    .uv = hm2.uv,
                    .outline_w = 0.00135,
                };
                qm.setBone1(&vm1, .head);
                qm.setBone1(&vm2, .head);
                const m1 = try mesh.addVert(vm1);
                const m2 = try mesh.addVert(vm2);

                _ = try mesh.addQuad(.{ .v = .{ m1, m2, t1, t0 }, .region = .body_skin });
                _ = try mesh.addQuad(.{ .v = .{ b0, b1, m1, t0 }, .region = .body_skin });
                _ = try mesh.addQuad(.{ .v = .{ b1, b2, m2, m1 }, .region = .body_skin });
                _ = try mesh.addQuad(.{ .v = .{ b2, b3, t1, m2 }, .region = .body_skin });
                col += 3;
            } else {
                const b0 = hi_rings[N_HI_ROWS - 1][col];
                const b1 = hi_rings[N_HI_ROWS - 1][(col + 1) % N_HI];
                _ = try mesh.addQuad(.{ .v = .{ b0, b1, t1, t0 }, .region = .body_skin });
                col += 1;
            }
        }
        std.debug.assert(col == N_HI);
    }

    // =========================================================================
    // 6. ANALYTIC ELLIPSOID 6x6 CROWN DOME CAP (Exact C2 continuation of `upperDomeParams`!)
    // =========================================================================
    var crown: [7][7]u32 = undefined;
    for (0..7) |i| crown[0][i] = top_ring[i];
    for (1..7) |i| crown[i][6] = top_ring[6 + i];
    for (1..7) |i| crown[6][6 - i] = top_ring[12 + i];
    for (1..6) |i| crown[6 - i][0] = top_ring[18 + i];

    const dm = upperDomeParams(sp);
    for (1..6) |r| {
        const vr = @as(f32, @floatFromInt(r)) / 6.0;
        for (1..6) |c| {
            const uc = @as(f32, @floatFromInt(c)) / 6.0;
            const pb = mesh.verts.items[crown[0][c]].pos;
            const pt = mesh.verts.items[crown[6][c]].pos;
            const pl = mesh.verts.items[crown[r][0]].pos;
            const pr = mesh.verts.items[crown[r][6]].pos;
            const p00 = mesh.verts.items[crown[0][0]].pos;
            const p06 = mesh.verts.items[crown[0][6]].pos;
            const p60 = mesh.verts.items[crown[6][0]].pos;
            const p66 = mesh.verts.items[crown[6][6]].pos;
            var p = pb.mul(1.0 - vr).add(pt.mul(vr)).add(pl.mul(1.0 - uc)).add(pr.mul(uc))
                .sub(p00.mul((1.0 - uc) * (1.0 - vr)).add(p06.mul(uc * (1.0 - vr))).add(p60.mul((1.0 - uc) * vr)).add(p66.mul(uc * vr)));

            // Project (x, z) directly onto the exact upper cranial ellipsoid surface -> ZERO boxy corners or flat top!
            const dz = p.z - dm.cz0;
            const rz_ref = if (dz >= 0) dm.hd_f else dm.hd_b;
            const r2_ell = (p.x / dm.hw) * (p.x / dm.hw) + (dz / rz_ref) * (dz / rz_ref);
            const y_ell = dm.cy + dm.hh * @sqrt(@max(0.01, 1.0 - std.math.clamp(r2_ell, 0.0, 0.99)));
            p.y = y_ell;

            var v: Vertex = .{ .pos = p, .uv = .{ 0.5, 1.0 }, .outline_w = 0.00145 };
            qm.setBone1(&v, .head);
            crown[r][c] = try mesh.addVert(v);
        }
    }
    for (0..6) |r| {
        for (0..6) |c| {
            _ = try mesh.addQuad(.{ .v = .{ crown[r][c], crown[r][c + 1], crown[r + 1][c + 1], crown[r + 1][c] }, .region = .body_skin });
        }
    }

    // =========================================================================
    // 7. ATTACH STYLE-ADAPTIVE 3D EYES, EYELASHES, EYEBROWS & ORAL ACCENT
    // =========================================================================
    try buildEyeAndBrow(mesh, sp, 1.0);
    try buildEyeAndBrow(mesh, sp, -1.0);
    try buildOralAccent(mesh, sp);
}
