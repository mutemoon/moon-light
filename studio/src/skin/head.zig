const std = @import("std");
const sh = @import("shared.zig");
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const Vec3 = sh.Vec3;
const CharSpec = spec.CharSpec;
const Region = spec.Region;
const QuadMesh = qm.QuadMesh;
const Vertex = qm.Vertex;

const N: usize = 24;
const N_HI: usize = 48;

inline fn isSplitEdge(e: usize) bool {
    return e <= 3 or e == 6 or e == 7 or e == 16 or e == 17 or e >= 20;
}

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
        for (1..24) |c| tmp[N_HI - c] = std.math.tau - tmp[c];
        th = tmp;
    }
    return th;
}

const lerp = sh.lerp;
const gauss = sh.gauss;
const smoothstep = sh.smoothstep;

const ShellSample = struct { p: Vec3, uv: [2]f32, blush: f32, nose_mask: f32 };
const UpperDomeParams = struct { cy: f32, hh: f32, hw: f32, hd_f: f32, hd_b: f32, cz0: f32 };

inline fn effCrownY(sp: CharSpec) f32 {
    return sp.y_chin + sp.head_h * (1.0 - 0.062 * sp.stylize_anime);
}

fn upperDomeParams(sp: CharSpec) UpperDomeParams {
    const st = sp.stylize_anime;
    const real_w = 1.0 - st;
    const eff_h = effCrownY(sp) - sp.y_chin;
    const hd_base = sp.head_d * 0.5 * (1.0 + 0.025 * st + 0.024 * real_w);
    return .{ .cy = sp.y_chin + eff_h * 0.50, .hh = eff_h * 0.50, .hw = sp.head_w * 0.5 * (1.0 + 0.052 * st + 0.042 * real_w), .hd_f = hd_base * (0.955 * st + 0.960 * real_w), .hd_b = hd_base * (1.105 * st + 1.065 * real_w), .cz0 = 0.0055 };
}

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
    const phi = std.math.asin(std.math.clamp((y_in - dm.cy) / dm.hh, -0.992, 0.995));
    const cp = @cos(phi);

    var rx: f32 = dm.hw * cp;
    var rz_f: f32 = dm.hd_f * cp;
    var rz_b: f32 = dm.hd_b * cp;
    var y = y_in;
    var lower: f32 = 0.0;

    if (phi < 0.0) {
        lower = std.math.clamp(-phi / (std.math.pi * 0.47), 0.0, 1.0);
        const anime_cheek = 0.945 + 0.055 * gauss(lower - 0.34, 0.25) - 0.045 * smoothstep(0.50, 0.92, lower);
        const anime_taper = (1.0 - (1.0 - sp.jaw_taper * 0.88) * std.math.pow(f32, lower, 1.62)) * anime_cheek;
        const jaw_w_p = std.math.clamp(sp.bone_params.jaw_width, 0.70, 1.30);
        const malar_w = 0.955 + 0.030 * gauss(lower - 0.14, 0.20);
        const gon_support = (0.040 + 0.078 * sex) * jaw_w_p * gauss(lower - 0.60, 0.22) * smoothstep(0.60, -0.15, cz);
        const real_jaw_base = std.math.clamp(lerp(0.64, 0.77, sex) * jaw_w_p, 0.54, 0.94);
        const real_taper = (1.0 - (1.0 - real_jaw_base) * std.math.pow(f32, lower, lerp(1.58, 1.92, sex))) * malar_w + gon_support;
        rx = dm.hw * std.math.pow(f32, @max(cp, 0.02), 0.92) * (anime_taper * st + real_taper * real_w);
        if (lower > 0.58) rx = @max(rx, lerp(0.0155, lerp(0.0195, 0.0265, sex), real_w) * (1.0 - 0.28 * ((lower - 0.58) / 0.42)));
        const side_back = smoothstep(0.30, -0.22, cz);
        rx = rx * (1.0 - side_back) + @max(rx, sp.neck_rx * (1.05 + 0.14 * (1.0 - lower))) * side_back;

        const submental_tuck = smoothstep(0.84, 1.0, lower) * (1.0 - 0.34 * gauss(sx, 0.34));
        const rz_f_anime = dm.hd_f * (0.995 - 0.165 * std.math.pow(f32, lower, 1.48)) * (1.0 - 0.30 * submental_tuck) + sp.chin_z_bias * 0.45 * gauss(lower - 0.72, 0.24);
        const rz_f_real = dm.hd_f * (1.005 - 0.115 * std.math.pow(f32, lower, 1.65) + 0.022 * sex * gauss(lower - 0.78, 0.20)) * (1.0 - 0.38 * submental_tuck);
        rz_f = rz_f_anime * st + rz_f_real * real_w;

        const occ_t = smoothstep(0.18, 0.88, lower);
        rz_b = dm.hd_b * (1.0 - 0.17 * lower * lower) * (1.0 - occ_t) + (sp.neck_rz * (1.18 + 0.16 * (1.0 - lower)) + 0.0065) * occ_t;
        y += (0.015 + 0.004 * st) * std.math.pow(f32, lower, 1.30) * smoothstep(0.06, 0.84, back + side * 0.44);
    } else {
        const pole_fade = smoothstep(0.18, 0.58, cp);
        const parietal_boss = (0.032 * real_w + 0.022 * st) * @sin(phi * 2.0) * smoothstep(0.20, -0.55, cz) * pole_fade;
        const temple_flat = -0.028 * real_w * (0.70 + 0.30 * sex) * gauss(phi - 0.26, 0.24) * gauss(side - 0.86, 0.24) * smoothstep(-0.15, 0.55, cz) * pole_fade;
        rx = dm.hw * cp * (1.0 + parietal_boss + temple_flat);
        rz_f = dm.hd_f * cp * (1.0 - 0.044 * real_w * sex * smoothstep(0.08, 0.68, phi) * pole_fade + 0.022 * st * @sin(phi * 2.0) * pole_fade);
        rz_b = dm.hd_b * cp * (1.0 + 0.035 * @sin(phi * 2.0) * pole_fade);
    }

    const plane_k = 0.032 * real_w * (0.65 + 0.35 * sex) * smoothstep(-0.15, 0.65, front) * smoothstep(0.25, 0.72, cp);
    return .{ .x = sx * rx * (1.0 + plane_k * sx * sx * cz * cz), .y = y, .z = dm.cz0 + (if (cz >= 0) cz * rz_f else cz * rz_b), .rx = rx, .rz_f = rz_f, .rz_b = rz_b, .lower = lower };
}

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

    if (st > 0.01) {
        const cb = sp.cheek_fullness * 0.65 * st * sh.gauss(y - sh.lerp(y_mouth, y_nose, 0.56), 0.026 * sc) * sh.gauss(ax - (sp.eye_x + 0.010 * sc), 0.024 * sc) * sh.smoothstep(0.35, 0.88, front);
        z += cb * 0.90;
        x += sgn_x * cb * 0.20;
    }
    if (real_w > 0.01) {
        const malar_h = (0.0056 + 0.0018 * sex) * sc * real_w * sh.gauss(y - (y_eye - 0.0185 * sc), 0.0135 * sc) * sh.gauss(ax - (sp.eye_x + 0.0175 * sc), 0.0185 * sc) * sh.smoothstep(0.25, 0.86, front);
        z += malar_h * 0.85;
        x += sgn_x * malar_h * 0.36;
        const buc_carve = (0.0014 + 0.0044 * sex) * sc * real_w * sh.gauss(y - sh.lerp(y_mouth, y_nose, 0.30), 0.0175 * sc) * sh.gauss(ax - (sp.eye_x + 0.018 * sc), 0.0155 * sc) * sh.smoothstep(0.20, 0.78, front);
        z -= buc_carve * 0.52;
        x -= sgn_x * buc_carve * 0.75;
        x += sgn_x * (0.0008 + 0.0034 * sex) * sc * real_w * sh.gauss(y - (y_chin + sh.lerp(0.028, 0.022, sex) * sc), 0.012 * sc) * sh.gauss(side - 0.78, 0.22) * sh.smoothstep(-0.25, 0.55, cz);
    }

    const brow_y = y_eye + sh.lerp(0.0168 - 0.0018 * sex, eh * 1.48, st) * sc;
    const brow_arch_y = brow_y + sh.lerp(0.0042 - 0.0016 * sex, 0.0032, st) * sc * sh.gauss(ax - (sp.eye_x + 0.006 * sc), 0.016 * sc);
    const glabella = sh.lerp(sh.lerp(0.0026, 0.0068, sex), 0.0008, st) * sc * sh.gauss(x, 0.0105 * sc) * sh.gauss(y - (brow_y - 0.0022 * sc), 0.0095 * sc);
    const brow_ridge = sh.lerp(sh.lerp(0.0052, 0.0096, sex), 0.0022, st) * sc * sh.gauss(ax - (sp.eye_x + 0.001 * sc), 0.021 * sc) * sh.gauss(y - brow_arch_y, sh.lerp(0.0078, 0.0110, st) * sc);
    z += (brow_ridge + glabella) * sh.smoothstep(0.42, 0.94, front);

    {
        const lx = ax - sp.eye_x;
        const ew_eff = ew * sh.lerp(1.08, 1.0, st);
        const eh_eff = eh * sh.lerp(1.16, 1.0, st);
        const u_eye = lx / @max(ew_eff, 0.006);
        const ly_tilt = (y - y_eye) - lx * sh.lerp(sh.lerp(0.11, 0.04, sex), sp.eye_tilt, st);
        const u_clamped = std.math.clamp(u_eye, -1.0, 1.0);
        const almond_env = @sqrt(@max(0.0, 1.0 - u_clamped * u_clamped));
        const up_lid_y = eh_eff * (0.96 * almond_env + 0.14 * @max(0.0, 1.0 - (u_eye + 0.16) * (u_eye + 0.16)));
        const lo_lid_y = -eh_eff * (0.82 * almond_env);

        z -= sh.lerp(sh.lerp(0.0084, 0.0112, sex), 0.0046, st) * sc * sh.gauss(lx, ew_eff * sh.lerp(1.36, 1.15, st) * 0.72) * sh.gauss(ly_tilt - eh_eff * 0.22, eh_eff * sh.lerp(2.15, 1.28, st) * 0.66) * sh.smoothstep(0.45, 0.95, front);
        const pocket_mask = sh.smoothstep(1.04, 0.72, @abs(u_eye)) * sh.smoothstep(up_lid_y + 0.0018 * sc, up_lid_y - 0.0016 * sc, ly_tilt) * sh.smoothstep(lo_lid_y - 0.0018 * sc, lo_lid_y + 0.0016 * sc, ly_tilt) * sh.smoothstep(0.48, 0.94, front);
        z -= sh.lerp(0.0095, 0.0056, st) * sc * pocket_mask;

        const lid_u_mask = sh.smoothstep(1.18, 0.74, @abs(u_eye)) * sh.smoothstep(0.46, 0.94, front);
        const fold_s = sh.lerp(0.0030, 0.0040, st) * sc;
        const up_lid_bulge = sh.lerp(sh.lerp(0.0078, 0.0086, sex), 0.0016, st) * sc * sh.gauss(ly_tilt - (up_lid_y + sh.lerp(0.0030, 0.0020, st) * sc), fold_s) * lid_u_mask;
        const lo_lid_bulge = sh.lerp(sh.lerp(0.0058, 0.0054, sex), 0.0012, st) * sc * sh.gauss(ly_tilt - (lo_lid_y - sh.lerp(0.0030, 0.0022, st) * sc), fold_s) * lid_u_mask;
        const up_crease = -sh.lerp(0.0042, 0.0005, st) * sc * sh.gauss(ly_tilt - (up_lid_y + sh.lerp(0.0066, 0.0048, st) * sc), 0.0022 * sc) * lid_u_mask;
        const lo_furrow = -sh.lerp(0.0022, 0.0002, st) * sc * sh.gauss(ly_tilt - (lo_lid_y - sh.lerp(0.0068, 0.0055, st) * sc), 0.0026 * sc) * lid_u_mask;
        z += up_lid_bulge + lo_lid_bulge + up_crease + lo_furrow;
    }

    const nose_f = sh.smoothstep(0.68, 0.96, front);
    const y_nasion = y_eye + sh.lerp(0.0042, 0.0018, st) * sc;
    const y_tip = y_nose + sh.lerp(sh.lerp(0.0032, 0.0020, sex), sp.nose_upturn * 0.95, st) * sc;
    const y_subnasale = y_nose - sh.lerp(0.0076, 0.0060, st) * sc;
    const nasion_dip = -sh.lerp(sh.lerp(0.0044, 0.0064, sex), 0.0030, st) * sc * sh.gauss(y - y_nasion, 0.0068 * sc) * sh.gauss(x, 0.0105 * sc);
    const bridge_t = std.math.clamp((y - y_tip) / @max(y_nasion - y_tip, 0.012), 0.0, 1.0);
    const bridge_env = sh.smoothstep(y_subnasale + 0.0018 * sc, y_tip + 0.0015 * sc, y) * sh.smoothstep(y_nasion + 0.0045 * sc, y_nasion - 0.0035 * sc, y);
    const bridge_w = sh.lerp(sh.lerp(0.0050, 0.0064, sex), 0.0042, st) * sc * (0.84 + 0.24 * (1.0 - bridge_t));
    const bridge_profile = sh.lerp(1.06 - 0.38 * bridge_t, 0.94 - 0.56 * bridge_t, st) + 0.09 * real_w * sex * @sin(bridge_t * std.math.pi);
    const bridge_h = sp.nose_protrusion * sh.lerp(0.82, 0.54, st) * bridge_profile * bridge_env * sh.gauss(x, bridge_w);
    const tip_h = sp.nose_protrusion * sh.lerp(0.78, 0.80, st) * sh.gauss(y - y_tip, sh.lerp(0.0062, 0.0050, st) * sc) * sh.gauss(x, sh.lerp(sh.lerp(0.0064, 0.0076, sex), 0.0048, st) * sc);
    const ala_x = sh.lerp(sh.lerp(0.0124, 0.0146, sex), 0.0080, st) * sc;
    const ala_y = y_nose - 0.0014 * sc;
    const ala_lobe = sh.lerp(sh.lerp(0.0115, 0.0132, sex), 0.0018, st) * sc * sh.gauss(ax - ala_x, 0.0050 * sc) * sh.gauss(y - ala_y, 0.0050 * sc);
    const ala_crease = -sh.lerp(0.0042, 0.0003, st) * sc * sh.gauss(ax - (ala_x + 0.0054 * sc), 0.0032 * sc) * sh.gauss(y - (ala_y + 0.0014 * sc), 0.0064 * sc);
    const nost_dip = -sh.lerp(sh.lerp(0.0078, 0.0092, sex), 0.0008, st) * sc * sh.gauss(ax - sh.lerp(sh.lerp(0.0072, 0.0086, sex), 0.0044, st) * sc, 0.0030 * sc) * sh.gauss(y - (y_nose - 0.0056 * sc), 0.0026 * sc);
    const columella = sh.lerp(0.0042, 0.0016, st) * sc * sh.gauss(x, 0.0028 * sc) * sh.gauss(y - (y_nose - 0.0042 * sc), 0.0034 * sc);
    const subnas_dip = -sh.lerp(0.0042, 0.0034, st) * sc * sh.gauss(y - y_subnasale, 0.0040 * sc) * sh.gauss(x, 0.012 * sc);

    z += (nasion_dip + bridge_h + tip_h + ala_lobe + ala_crease + nost_dip + columella + subnas_dip) * nose_f;
    y += (0.0020 * st + 0.0012 * real_w * (1.0 - sex)) * sc * sh.gauss(y - y_tip, 0.0052 * sc) * sh.gauss(x, 0.0060 * sc) * nose_f;
    const nose_mask = std.math.clamp(sh.gauss(y - y_tip, 0.0055 * sc) * sh.gauss(x, 0.0058 * sc) * sh.smoothstep(0.82, 0.99, front), 0.0, 1.0);

    const mw = sp.mouth_half_w * sh.lerp(sh.lerp(1.24, 1.38, sex), 0.88, st);
    const lip_h_u = sh.lerp(sh.lerp(0.0058, 0.0054, sex), 0.0035, st) * sc;
    const lip_h_l = sh.lerp(sh.lerp(0.0068, 0.0064, sex), 0.0040, st) * sc;
    const phil_v = sh.gauss(y - sh.lerp(y_mouth + lip_h_u * 1.15, y_subnasale, 0.45), (y_subnasale - y_mouth) * 0.36);
    const phil_dimple = -sh.lerp(0.0040, 0.0009, st) * sc * sh.gauss(x, 0.0036 * sc) * phil_v;
    const phil_cols = sh.lerp(0.0028, 0.0006, st) * sc * sh.gauss(ax - 0.0056 * sc, 0.0026 * sc) * phil_v;

    const u_lip_x = ax / @max(mw, 0.008);
    const cupids_bow_dy = sh.lerp(0.0026, 0.0006, st) * sc * (sh.gauss(ax - mw * 0.28, mw * 0.19) - 0.72 * sh.gauss(x, mw * 0.15));
    const smile_corner_dy = sh.lerp(sh.lerp(0.0014, -0.0005, sex), 0.0018, st) * sc * sh.smoothstep(0.35, 1.05, u_lip_x);
    const up_y = y_mouth + lip_h_u * 0.62 + cupids_bow_dy + smile_corner_dy * 0.32;
    const up_lip = sh.lerp(sh.lerp(0.0112, 0.0098, sex), 0.0054, st) * sc * (1.0 + sh.lerp(0.28, 0.08, st) * sh.gauss(x, mw * 0.22)) * sh.gauss(y - up_y, lip_h_u * 0.72) * sh.smoothstep(1.16, 0.08, u_lip_x * u_lip_x);
    const lo_y = y_mouth - lip_h_l * 0.68 + smile_corner_dy * 0.22;
    const lo_lip = sh.lerp(sh.lerp(0.0118, 0.0100, sex), 0.0048, st) * sc * (1.0 + sh.lerp(0.22, 0.06, st) * sh.gauss(ax - mw * 0.24, mw * 0.26)) * sh.gauss(y - lo_y, lip_h_l * 0.74) * sh.smoothstep(1.04, 0.04, u_lip_x * u_lip_x);
    const seam_y = y_mouth + smile_corner_dy;
    const mouth_seam = -sh.lerp(0.0076, 0.0024, st) * sc * sh.gauss(y - seam_y, 0.0020 * sc) * sh.smoothstep(1.10, 0.0, u_lip_x * u_lip_x);
    const mod_dimple = -sh.lerp(sh.lerp(0.0042, 0.0050, sex), 0.0005, st) * sc * sh.gauss(ax - mw * 1.02, 0.0040 * sc) * sh.gauss(y - seam_y, 0.0046 * sc);
    const chin_dip = -sh.lerp(sh.lerp(0.0068, 0.0080, sex), 0.0036, st) * sc * sh.gauss(y - sh.lerp(y_chin, y_mouth, 0.56), 0.0052 * sc) * sh.gauss(x, sh.lerp(0.017, 0.013, st) * sc);
    const chin_pad = sh.lerp(sh.lerp(0.0086, 0.0108, sex), 0.0056, st) * sc * sh.gauss(y - (y_chin + sh.lerp(0.0110, 0.0092, st) * sc), 0.0092 * sc) * sh.gauss(x, sh.lerp(sh.lerp(0.0150, 0.0210, sex), 0.0130, st) * sc);

    z += (phil_dimple + phil_cols + up_lip + lo_lip + mouth_seam + mod_dimple + chin_dip + chin_pad) * sh.smoothstep(0.64, 0.96, front);
    return .{
        .p = Vec3.init(x, y, z),
        .uv = .{ std.math.clamp(0.5 + x / (sp.head_w * 1.06), 0.0, 1.0), std.math.clamp((y - y_chin) / (sp.head_h * 0.82), 0.0, 1.0) },
        .blush = st * sh.gauss(y - (y_eye - 0.024 * sc), 0.015 * sc) * sh.gauss(ax - (sp.eye_x + 0.005 * sc), 0.020 * sc) * sh.smoothstep(0.42, 0.92, front),
        .nose_mask = nose_mask,
    };
}

fn solveThetaForX(sp: CharSpec, y_target: f32, x_target: f32) f32 {
    const rx = @max(evalMacroCranium(sp, y_target, 0.0).rx, 0.02);
    return (if (x_target >= 0) @as(f32, 1.0) else -1.0) * std.math.asin(std.math.clamp(@abs(x_target) / rx, 0.0, 0.92));
}

inline fn hv(mesh: *QuadMesh, pos: Vec3, uv: [2]f32, ow: f32, spec_v: f32, extra_v: f32) !u32 {
    return sh.addBone1Vert(mesh, pos, uv, ow, spec_v, extra_v, .head);
}

fn buildSculptedEar(mesh: *QuadMesh, root_ring: [14]u32, sp: CharSpec, side: f32) !void {
    const st = sp.stylize_anime;
    const real_w = 1.0 - st;
    const sex = sp.sex;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);
    var center = Vec3{};
    for (root_ring) |vi| center = center.add(mesh.verts.items[vi].pos);
    center = center.mul(1.0 / 14.0);
    center.y += 0.0045 * sc;

    const e_out = Vec3.init(side * 0.955, 0.04, -0.295).norm();
    const e_up = Vec3.init(side * 0.05, 0.945, -0.322).norm();
    const e_back = Vec3.init(-side * 0.29, -0.322, -0.901).norm();
    const ear_h = sh.lerp(sh.lerp(0.056, 0.061, sex), 0.046, st) * sc;
    const ear_w = sh.lerp(sh.lerp(0.028, 0.031, sex), 0.024, st) * sc;
    const ear_prot = sh.lerp(sh.lerp(0.0115, 0.0128, sex), 0.0110, st) * sc;
    const grid_rc = [14][2]f32{ .{ 0.0, 0.0 }, .{ 1.0 / 3.0, 0.0 }, .{ 2.0 / 3.0, 0.0 }, .{ 1.0, 0.0 }, .{ 1.0, 0.25 }, .{ 1.0, 0.50 }, .{ 1.0, 0.75 }, .{ 1.0, 1.0 }, .{ 2.0 / 3.0, 1.0 }, .{ 1.0 / 3.0, 1.0 }, .{ 0.0, 1.0 }, .{ 0.0, 0.75 }, .{ 0.0, 0.50 }, .{ 0.0, 0.25 } };
    const ly_cfgs = [4]struct { suv: f32, o0: f32, op: f32, olobe: f32, hsh: f32 }{
        .{ .suv = 0.88, .o0 = 0.14, .op = 0.42, .olobe = 0, .hsh = 0.0012 },
        .{ .suv = 1.04, .o0 = 0.20, .op = 0.86, .olobe = 0.0015, .hsh = 0.0020 },
        .{ .suv = 0.90, .o0 = 0.24, .op = 0.78, .olobe = 0.0016, .hsh = -0.0038 * (0.60 + 0.40 * real_w) },
        .{ .suv = 0.66, .o0 = 0.12, .op = 0.36, .olobe = 0, .hsh = -0.0046 },
    };

    var layers: [4][14]u32 = undefined;
    for (0..4) |ly| {
        const lc = ly_cfgs[ly];
        for (0..14) |i| {
            const u_back = if (side > 0) grid_rc[i][0] else (1.0 - grid_rc[i][0]);
            const ang = std.math.atan2(grid_rc[i][1] * 2.0 - 1.0, u_back * 2.0 - 1.0);
            const su = @cos(ang);
            const sv = @sin(ang);
            const u_coord = (su * 0.50 * (0.86 + 0.26 * sh.smoothstep(-0.75, 0.65, sv)) * (1.0 - 0.24 * sh.smoothstep(-0.20, -1.0, sv)) + 0.16 + 0.12 * sh.smoothstep(-0.65, 0.70, sv)) * ear_w;
            const post_w = sh.smoothstep(-0.82, 0.88, su);
            const helix_w = sh.smoothstep(-0.32, 0.58, su) * sh.smoothstep(-0.72, 0.10, sv);
            const lobe_w = sh.smoothstep(0.05, -0.85, sv);
            const tragus = 0.0028 * sh.smoothstep(-0.15, -0.92, su) * sh.gauss(sv + 0.16, 0.44);
            const out_off = ear_prot * (lc.o0 + lc.op * post_w) + lc.olobe * lobe_w + (if (ly == 3) tragus else 0.0);
            const back_shift = lc.hsh * helix_w - (if (ly == 2) 0.0012 * lobe_w else 0.0) - (if (ly == 3) 0.0016 * (tragus / 0.0028) else 0.0);
            const p_target = center.add(e_back.mul(u_coord * lc.suv + back_shift)).add(e_up.mul(sv * 0.50 * ear_h * lc.suv)).add(e_out.mul(out_off));
            const pos = if (ly == 0) mesh.verts.items[root_ring[i]].pos.mul(0.35).add(p_target.mul(0.65)) else p_target;
            layers[ly][i] = try hv(mesh, pos, .{ 0.5, 0.5 }, if (ly == 1 or ly == 2) 0.00125 else 0.0004, 0.25, 0.0);
        }
    }
    try mesh.bridgeClosed(&root_ring, &layers[0], .body_skin);
    for (0..3) |ly| try mesh.bridgeClosed(&layers[ly], &layers[ly + 1], .body_skin);

    var cap: [5][4]u32 = undefined;
    sh.fillGridBorder(5, 4, &cap, &layers[3]);
    for (1..4) |r| {
        const vr = @as(f32, @floatFromInt(r)) / 4.0;
        for (1..3) |c| {
            const uc = @as(f32, @floatFromInt(c)) / 3.0;
            var p = sh.coonsCellPos(mesh, &cap, r, c, 4, 3);
            const u_back = if (side > 0) uc else (1.0 - uc);
            const concha = sh.gauss(u_back - 0.34, 0.32) * sh.gauss(vr - 0.42, 0.28);
            const antihelix = sh.gauss(u_back - 0.68, 0.24) * sh.gauss(vr - 0.62, 0.30);
            const depth = (-0.0052 * (0.72 + 0.28 * real_w) * concha + 0.0028 * (0.65 + 0.35 * real_w) * antihelix) * sc;
            p = p.add(e_out.mul(depth)).add(e_back.mul(-0.0022 * concha * sc));
            cap[r][c] = try hv(mesh, p, .{ 0.5, 0.5 }, 0.0002, 0.15, 0.0);
        }
    }
    try sh.emitGridQuads(mesh, &cap, 4, 3, .body_skin);
}

fn emitDualStrip(mesh: *QuadMesh, pts: []const [2]Vec3, ow0: f32, ow1: f32, spec_v: f32, flip: ?bool, reg: Region) !void {
    var lo: [13]u32 = undefined;
    var hi: [13]u32 = undefined;
    for (pts, 0..) |pr, i| {
        lo[i] = try hv(mesh, pr[0], .{ 0, 0 }, ow0, spec_v, 0.0);
        hi[i] = try hv(mesh, pr[1], .{ 0, 0 }, ow1, spec_v, 0.0);
    }
    if (flip) |fl| try sh.bridgeOpenSided(mesh, lo[0..pts.len], hi[0..pts.len], fl, reg) else try mesh.bridgeOpen(lo[0..pts.len], hi[0..pts.len], reg);
}

fn buildEyeAndBrow(mesh: *QuadMesh, sp: CharSpec, side: f32) !void {
    const st = sp.stylize_anime;
    const real_w = 1.0 - st;
    const sex = sp.sex;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);

    const cx = side * sp.eye_x;
    const cy = sp.yEye();
    const ew = sp.eye_half_w * sh.lerp(1.08, 1.0, st);
    const eh = sp.eye_half_h * sh.lerp(1.16, 1.0, st);
    const tilt = sh.lerp(sh.lerp(0.11, 0.04, sex), sp.eye_tilt, st);
    const eye_z = evalMacroCranium(sp, cy, solveThetaForX(sp, cy, cx)).z - sh.lerp(sh.lerp(0.0050, 0.0068, sex), 0.0042, st) * sc;

    const NU: usize = 8;
    const NV: usize = 6;
    var sgrid: [NV + 1][NU + 1]u32 = undefined;
    const s_w = ew * sh.lerp(1.06, 0.96, st);
    const s_h = eh * sh.lerp(1.30, 0.90, st);
    const curv_x = sh.lerp(0.0082, 0.0110, st) * sc;
    const curv_y = sh.lerp(0.0058, 0.0044, st) * sc;
    for (0..NV + 1) |j| {
        const fv = @as(f32, @floatFromInt(j)) / @as(f32, NV);
        const ny = fv * 2.0 - 1.0;
        for (0..NU + 1) |i| {
            const fu = @as(f32, @floatFromInt(i)) / @as(f32, NU);
            const nx = fu * 2.0 - 1.0;
            const lx = nx * s_w;
            const ly = ny * s_h * @sqrt(@max(0.05, 1.0 - sh.lerp(0.66, 0.88, st) * nx * nx));
            sgrid[j][i] = try hv(mesh, Vec3.init(cx + lx, cy + ly + (lx * side) * tilt, eye_z - curv_x * (nx * nx) - curv_y * (ny * ny)), .{ fu, fv }, 0.0, 0.28, 0.0);
        }
    }
    try sh.emitGridQuads(mesh, &sgrid, NV, NU, .eye_sclera);

    const iris_rx = ew * sh.lerp(0.36, 0.69, st);
    const iris_ry = sh.lerp(iris_rx * 1.02, eh * 0.96, st);
    const iris_cx = cx - side * (0.0008 * st);
    const iris_cy = cy + eh * sh.lerp(0.06, 0.05, st);
    var igrid: [9][9]u32 = undefined;
    for (0..9) |j| {
        const ny = (@as(f32, @floatFromInt(j)) / 8.0) * 2.0 - 1.0;
        for (0..9) |i| {
            const nx = (@as(f32, @floatFromInt(i)) / 8.0) * 2.0 - 1.0;
            const dx = nx * @sqrt(@max(0.0, 1.0 - 0.5 * ny * ny));
            const dy = ny * @sqrt(@max(0.0, 1.0 - 0.5 * nx * nx));
            const lx = dx * iris_rx;
            const ly = dy * iris_ry;
            const u_n = lx / @max(s_w, 0.005);
            const v_n = ly / @max(s_h, 0.004);
            const rim_z = eye_z + sh.lerp(0.0007, 0.0018, st) * sc - curv_x * (u_n * u_n) - curv_y * (v_n * v_n);
            const depth_mod = sh.lerp(0.0007, -0.0015, st) * sc * @max(0.0, 1.0 - (dx * dx + dy * dy));
            igrid[j][i] = try hv(mesh, Vec3.init(iris_cx + lx, iris_cy + ly + (lx * side) * tilt * 0.5, rim_z + depth_mod), .{ 0.5 + dx * 0.48, 0.5 - dy * 0.48 }, 0.0, 0.9, 0.0);
        }
    }
    try sh.emitGridQuads(mesh, &igrid, 8, 8, .eye_iris);

    var pts: [13][2]Vec3 = undefined;
    for (0..13) |i| {
        const t = @as(f32, @floatFromInt(i)) / 12.0;
        const s_pos = sh.lerp(-0.92 + t * 1.92, -0.98 + t * 2.16, st);
        const lx = side * s_pos * ew;
        const arch = @sin(std.math.clamp(t / sh.lerp(0.98, 0.90, st), 0.0, 1.0) * std.math.pi);
        const wing_lift = sh.smoothstep(0.76, 1.0, t) * (0.0036 * st + 0.0010 * real_w * (1.0 - sex)) * sc;
        const y_base = cy + eh * (sh.lerp(0.04, 0.04, st) + sh.lerp(0.86, 0.78, st) * std.math.pow(f32, @max(arch, 0.0), 0.65)) + wing_lift + (lx * side) * tilt;
        const thick = sh.lerp((0.00055 + 0.00125 * (1.0 - 0.35 * sex) * @sin(t * std.math.pi)) * sc, (0.0016 + 0.0048 * @sin(t * std.math.pi) * (0.65 + 0.55 * t)) * sc, st);
        const z_arc = eye_z + sh.lerp(0.0018, 0.0040, st) * sc - curv_x * 1.04 * (s_pos * s_pos);
        pts[i] = .{ Vec3.init(cx + lx, y_base - thick * 0.45, z_arc + 0.0004), Vec3.init(cx + lx, y_base + thick * 0.65, z_arc + sh.lerp(0.0012, 0.0026, st) * sc) };
    }
    try emitDualStrip(mesh, &pts, 0.0002 * st, 0.0003 * st, 0.0, side <= 0, .eyelash);

    if (st > 0.25) {
        for (0..9) |i| {
            const t = @as(f32, @floatFromInt(i)) / 8.0;
            const lx = side * (-0.78 + t * 1.62) * ew;
            const arch = @sin(t * std.math.pi);
            const y_c = cy + eh * (0.58 + 0.56 * arch) + 0.0022 * sc + (lx * side) * tilt;
            const z_c = headShellPoint(sp, y_c, solveThetaForX(sp, y_c, cx + lx)).p.z + 0.0008 * sc;
            const th = (0.00038 + 0.00042 * arch) * sh.smoothstep(0.25, 0.70, st) * sc;
            pts[i] = .{ Vec3.init(cx + lx, y_c - th, z_c), Vec3.init(cx + lx, y_c + th, z_c + 0.0002) };
        }
        try emitDualStrip(mesh, pts[0..9], 0.0, 0.0, 0.0, side <= 0, .eyebrow);
    }

    for (0..7) |i| {
        const t = @as(f32, @floatFromInt(i)) / 6.0;
        const s_pos = -0.60 + t * 1.50;
        const lx = side * s_pos * ew;
        const dip = @sin(t * std.math.pi);
        const y_base = cy - eh * (0.46 + 0.34 * dip) + (lx * side) * tilt * 0.7;
        const thick = sh.lerp(0.00040 * (1.0 - 0.35 * sex), 0.0007 + 0.0008 * dip, st) * sc;
        const z_arc = eye_z + sh.lerp(0.0012, 0.0032, st) * sc - curv_x * (s_pos * s_pos);
        pts[i] = .{ Vec3.init(cx + lx, y_base - thick, z_arc), Vec3.init(cx + lx, y_base + thick * 0.35, z_arc + 0.0003) };
    }
    try emitDualStrip(mesh, pts[0..7], 0.0, 0.0, 0.0, side <= 0, .eyelash);

    for (0..9) |i| {
        const t = @as(f32, @floatFromInt(i)) / 8.0;
        const lx = side * sh.lerp(-1.10 + t * 2.42, -0.88 + t * 1.92, st) * (ew * sh.lerp(0.98, 1.04, st));
        const arch_real = sh.lerp(0.0054 * @sin(t * std.math.pi) + 0.0018 * t, 0.0020 * @sin(t * std.math.pi) + 0.0016 * t, sex) * sc;
        const y_b = cy + sh.lerp((0.0148 - 0.0020 * sex) * sc, eh * 1.72, st) + sh.lerp(arch_real, (0.0052 * @sin(t * std.math.pi) - 0.0016 * t) * sc, st);
        const thick = sh.lerp(sh.lerp(0.0011 + 0.0017 * (1.0 - 0.55 * t), 0.0018 + 0.0028 * (1.0 - 0.42 * t), sex) * @sin(@min(t * 1.06 + 0.08, 1.0) * std.math.pi) * sc, (0.00085 + 0.00135 * (1.0 - 0.50 * t) * @sin(@min(t * 1.08 + 0.08, 1.0) * std.math.pi)) * sc, st);
        const bx = cx + lx;
        const z_b = headShellPoint(sp, y_b, solveThetaForX(sp, y_b, bx)).p.z + sh.lerp(0.0009, 0.0014, st) * sc;
        pts[i] = .{ Vec3.init(bx, y_b - thick * 0.5, z_b), Vec3.init(bx, y_b + thick * 0.5, z_b + 0.0004) };
    }
    try emitDualStrip(mesh, pts[0..9], 0.0, 0.0, 0.0, side <= 0, .eyebrow);
}

fn buildOralAccent(mesh: *QuadMesh, sp: CharSpec) !void {
    const st = sp.stylize_anime;
    const sex = sp.sex;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);
    const my = sp.yMouth();
    const mw = sp.mouth_half_w * sh.lerp(sh.lerp(1.16, 1.28, sex), 0.90, st);
    var pts: [11][2]Vec3 = undefined;
    for (0..11) |i| {
        const s = (@as(f32, @floatFromInt(i)) / 10.0) * 2.0 - 1.0;
        const x = s * mw;
        const smile_y = if (st > 0.30) my + (0.0024 * s * s - 0.0004 * (1.0 - s * s)) * sc else my + sh.lerp(0.0012, -0.0004, sex) * s * s * sc;
        const z = headShellPoint(sp, smile_y, solveThetaForX(sp, smile_y, x)).p.z + sh.lerp(0.0008, 0.0014, st) * sc;
        const th = sh.lerp(0.00036 + 0.00054 * (1.0 - s * s), 0.00042 + 0.00078 * (1.0 - s * s), st) * sc;
        pts[i] = .{ Vec3.init(x, smile_y - th, z), Vec3.init(x, smile_y + th * 0.85, z + 0.0002) };
    }
    try emitDualStrip(mesh, &pts, 0.0, 0.0, 0.3, null, .lip);
    if (st > 0.40) {
        const ny = sp.yNose() + sp.nose_upturn * 0.45;
        const nz = headShellPoint(sp, ny, 0.0).p.z + 0.0008 * sc;
        const k = sh.smoothstep(0.40, 0.80, st) * sc;
        _ = try mesh.addQuad(.{ .v = .{
            try hv(mesh, Vec3.init(-0.0011 * k, ny - 0.0013 * k, nz - 0.0003 * k), .{ 0, 0 }, 0.0, 0.0, 0.0),
            try hv(mesh, Vec3.init(0.0011 * k, ny - 0.0013 * k, nz - 0.0003 * k), .{ 0, 0 }, 0.0, 0.0, 0.0),
            try hv(mesh, Vec3.init(0.0007 * k, ny + 0.0018 * k, nz + 0.0003 * k), .{ 0, 0 }, 0.0, 0.0, 0.0),
            try hv(mesh, Vec3.init(-0.0007 * k, ny + 0.0018 * k, nz + 0.0003 * k), .{ 0, 0 }, 0.0, 0.0, 0.0),
        }, .region = .lip });
    }
}

fn buildAnatomicalRowYs(sp: CharSpec) [20]f32 {
    const st = sp.stylize_anime;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);
    const y_chin = sp.y_chin;
    const y_mouth = sp.yMouth();
    const y_nose = sp.yNose();
    const y_eye = sp.yEye();
    const y_crown = effCrownY(sp);
    const lip_h = sh.lerp(0.0060, 0.0038, st) * sc;
    const eh = @max(sp.eye_half_h * sh.lerp(1.16, 1.0, st), 0.0072 * sc);
    const y_brow = y_eye + sh.lerp(0.0168, eh * 1.48, st) * sc;
    var ys = [20]f32{
        y_chin + 0.0035 * sc,   lerp(y_chin, y_mouth, 0.28), lerp(y_chin, y_mouth, 0.56),                        y_mouth - lip_h * 1.06,
        y_mouth - lip_h * 0.48, y_mouth,                     y_mouth + lip_h * 0.52,                             lerp(y_mouth + lip_h * 1.08, y_nose - 0.005 * sc, 0.50),
        y_nose - 0.0058 * sc,   y_nose + 0.0022 * sc,        lerp(y_nose + 0.003 * sc, y_eye - eh * 1.25, 0.52), y_eye - eh * 1.28,
        y_eye - eh * 0.65,      y_eye,                       y_eye + eh * 0.72,                                  @min(y_brow - 0.0028 * sc, y_eye + eh * 1.32),
        y_brow,                 lerp(y_brow, y_crown, 0.28), lerp(y_brow, y_crown, 0.56),                        lerp(y_brow, y_crown, 0.80),
    };
    for (1..ys.len) |i| {
        const min_step: f32 = if (i >= 3 and i <= 6) 0.0022 * sc else 0.0034 * sc;
        if (ys[i] < ys[i - 1] + min_step) ys[i] = ys[i - 1] + min_step;
    }
    if (ys[19] > y_crown - 0.013 * sc) ys[19] = y_crown - 0.013 * sc;
    return ys;
}

fn headOutlineW(theta: f32, is_lower: bool) f32 {
    const cz = @cos(theta);
    const sx = @sin(theta);
    const prof_mid = sh.gauss(sx, 0.16) * @max(0.0, cz);
    const ant_groove = if (is_lower) sh.smoothstep(-0.05, 0.40, cz) * (1.0 - prof_mid) else 0.0;
    return if (is_lower or @abs(sx) > 0.62 or cz < 0.0) (0.00140 * (1.0 - ant_groove) + 0.00016 * ant_groove) else 0.00028;
}

fn bridgeSplitRing(mesh: *QuadMesh, sp: CharSpec, th_hi: [N_HI]f32, lo_ring: []const u32, hi_ring: []const u32, y_mid: f32, is_bottom: bool) !void {
    const st = sp.stylize_anime;
    const step24 = std.math.tau / @as(f32, N);
    const c_ring = if (is_bottom) lo_ring else hi_ring;
    const f_ring = if (is_bottom) hi_ring else lo_ring;
    var col: usize = 0;
    for (0..N) |e| {
        const reg: Region = if (is_bottom and st > 0.35 and @cos((@as(f32, @floatFromInt(e)) + 0.5) * step24) > 0.25) .face_skin else .body_skin;
        if (isSplitEdge(e)) {
            const c0 = c_ring[e];
            const c1 = c_ring[(e + 1) % N];
            const f = [4]u32{ f_ring[col], f_ring[(col + 1) % N_HI], f_ring[(col + 2) % N_HI], f_ring[(col + 3) % N_HI] };
            var m: [2]u32 = undefined;
            for (0..2) |mi| {
                const th = th_hi[(col + 1 + mi) % N_HI];
                const hm = headShellPoint(sp, y_mid, th);
                const v = mesh.verts.items;
                const pc_a = v[if (mi == 0) c0 else c1].pos;
                const pc_b = v[if (mi == 0) c1 else c0].pos;
                const pf = v[f[1 + mi]].pos;
                const mp = if (is_bottom) pc_a.mul(0.32).add(pc_b.mul(0.16)).add(pf.mul(0.34)).add(hm.p.mul(0.18)) else pf.mul(0.30).add(pc_a.mul(0.30)).add(pc_b.mul(0.12)).add(hm.p.mul(0.28));
                m[mi] = try hv(mesh, mp, hm.uv, if (is_bottom) headOutlineW(th, true) else 0.00135, 0.0, if (is_bottom) hm.blush else 0.0);
            }
            try sh.emitSplitQuadFan(mesh, c0, c1, f[0], f[1], f[2], f[3], m[0], m[1], !is_bottom, if (is_bottom) reg else .body_skin);
            col += 3;
        } else {
            const bo = if (is_bottom) e else col;
            const bn = if (is_bottom) N else N_HI;
            const to = if (is_bottom) col else e;
            const tn = if (is_bottom) N_HI else N;
            _ = try mesh.addQuad(.{ .v = .{ lo_ring[bo], lo_ring[(bo + 1) % bn], hi_ring[(to + 1) % tn], hi_ring[to] }, .region = reg });
            col += 1;
        }
    }
    std.debug.assert(col == N_HI);
}

pub fn buildHead(mesh: *QuadMesh, sp: CharSpec, neck_ring: [N]u32) !void {
    const row_ys = buildAnatomicalRowYs(sp);
    const th_hi = buildHiThetas();
    const step24 = std.math.tau / @as(f32, N);
    const st = sp.stylize_anime;
    const sc = std.math.clamp(sp.head_h / 0.225, 0.78, 1.25);

    var ring0: [N]u32 = undefined;
    for (0..N) |k| {
        const theta = @as(f32, @floatFromInt(k)) * step24;
        const hp = headShellPoint(sp, row_ys[0], theta);
        const np = mesh.verts.items[neck_ring[k]].pos;
        const p1_y = headShellPoint(sp, row_ys[1], theta).p.y;
        const blend_w = sh.smoothstep(0.48, -0.28, @cos(theta)) * (0.34 + 0.10 * (1.0 - st));
        var pos = hp.p.mul(1.0 - blend_w).add(np.mul(blend_w));
        const lo_y = @min(np.y + 0.0045 * sc, p1_y - 0.0048 * sc);
        pos.y = std.math.clamp(pos.y, lo_y, @max(lo_y + 0.0012 * sc, p1_y - 0.0036 * sc));
        ring0[k] = try hv(mesh, pos, hp.uv, headOutlineW(theta, true), hp.nose_mask, hp.blush);
    }

    var submental_ring: [N]u32 = undefined;
    for (0..N) |k| {
        const theta = @as(f32, @floatFromInt(k)) * step24;
        const cz = @cos(theta);
        const front = @max(0.0, cz);
        const np = mesh.verts.items[neck_ring[k]].pos;
        const jp = mesh.verts.items[ring0[k]].pos;
        const t_rad: f32 = 0.44 + 0.06 * front;
        const spos = Vec3.init(np.x + (jp.x - np.x) * t_rad, np.y + (jp.y - np.y) * (0.54 + 0.28 * front) + (0.0016 + 0.0014 * st) * sc * front, np.z + (jp.z - np.z) * t_rad);
        const prof_mid_s = gauss(@sin(theta), 0.16) * front;
        const ant_groove_s = smoothstep(-0.05, 0.40, cz) * (1.0 - prof_mid_s);
        const sub_out = (0.00140 * (1.0 - prof_mid_s) + 0.00078 * prof_mid_s) * (1.0 - ant_groove_s) + 0.00016 * ant_groove_s;
        submental_ring[k] = try sh.addBone2Vert(mesh, spos, .{ @as(f32, @floatFromInt(k)) / @as(f32, N), spos.y / sp.height }, sub_out, 0.0, 0.0, .neck, 0.48, .head);
    }
    try mesh.bridgeClosed(&neck_ring, &submental_ring, .body_skin);
    try mesh.bridgeClosed(&submental_ring, &ring0, .body_skin);

    const N_HI_ROWS: usize = 18;
    var hi_rings: [N_HI_ROWS][N_HI]u32 = undefined;
    for (0..N_HI_ROWS) |hi_r| for (0..N_HI) |c| {
        const hp = headShellPoint(sp, row_ys[hi_r + 1], th_hi[c]);
        hi_rings[hi_r][c] = try hv(mesh, hp.p, hp.uv, headOutlineW(th_hi[c], hi_r <= 1), hp.nose_mask, hp.blush);
    };
    try bridgeSplitRing(mesh, sp, th_hi, &ring0, &hi_rings[0], 0.5 * (row_ys[0] + row_ys[1]), true);

    const EAR_R0: usize = 7;
    const EAR_R1: usize = 11;
    for (0..N_HI_ROWS - 1) |hi_r| {
        for (0..N_HI) |c| {
            const nc = (c + 1) % N_HI;
            if ((hi_r >= EAR_R0 and hi_r < EAR_R1) and ((c >= 14 and c < 17) or (c >= 31 and c < 34))) continue;
            const th_mid = 0.5 * (th_hi[c] + (if (nc == 0) std.math.tau else th_hi[nc]));
            const reg: Region = if (st > 0.35 and @cos(th_mid) > -0.10 and hi_r <= 15) .face_skin else .body_skin;
            _ = try mesh.addQuad(.{ .v = .{ hi_rings[hi_r][c], hi_rings[hi_r][nc], hi_rings[hi_r + 1][nc], hi_rings[hi_r + 1][c] }, .region = reg });
        }
    }

    for ([2]struct { c0: usize, side: f32 }{ .{ .c0 = 14, .side = 1.0 }, .{ .c0 = 31, .side = -1.0 } }) |es| {
        try buildSculptedEar(mesh, .{ hi_rings[EAR_R0][es.c0], hi_rings[EAR_R0][es.c0 + 1], hi_rings[EAR_R0][es.c0 + 2], hi_rings[EAR_R0][es.c0 + 3], hi_rings[EAR_R0 + 1][es.c0 + 3], hi_rings[EAR_R0 + 2][es.c0 + 3], hi_rings[EAR_R0 + 3][es.c0 + 3], hi_rings[EAR_R1][es.c0 + 3], hi_rings[EAR_R1][es.c0 + 2], hi_rings[EAR_R1][es.c0 + 1], hi_rings[EAR_R1][es.c0], hi_rings[EAR_R0 + 3][es.c0], hi_rings[EAR_R0 + 2][es.c0], hi_rings[EAR_R0 + 1][es.c0] }, sp, es.side);
    }

    var top_ring: [N]u32 = undefined;
    for (0..N) |k| {
        const hp = headShellPoint(sp, row_ys[19], @as(f32, @floatFromInt(k)) * step24);
        top_ring[k] = try hv(mesh, hp.p, hp.uv, 0.00145, 0.0, 0.0);
    }
    try bridgeSplitRing(mesh, sp, th_hi, &hi_rings[N_HI_ROWS - 1], &top_ring, 0.5 * (row_ys[18] + row_ys[19]), false);

    var crown: [7][7]u32 = undefined;
    sh.fillGridBorder(7, 7, &crown, &top_ring);
    const dm = upperDomeParams(sp);
    for (1..6) |r| for (1..6) |c| {
        var p = sh.coonsCellPos(mesh, &crown, r, c, 6, 6);
        const dz = p.z - dm.cz0;
        const rz_ref = if (dz >= 0) dm.hd_f else dm.hd_b;
        p.y = dm.cy + dm.hh * @sqrt(@max(0.01, 1.0 - std.math.clamp((p.x / dm.hw) * (p.x / dm.hw) + (dz / rz_ref) * (dz / rz_ref), 0.0, 0.99)));
        crown[r][c] = try hv(mesh, p, .{ 0.5, 1.0 }, 0.00145, 0.0, 0.0);
    };
    try sh.emitGridQuads(mesh, &crown, 6, 6, .body_skin);

    for ([2]f32{ 1.0, -1.0 }) |sd| try buildEyeAndBrow(mesh, sp, sd);
    try buildOralAccent(mesh, sp);
}
