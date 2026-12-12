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
const lerp = bs.lerp;

const ToothDef = struct { center: Vec3, ux: Vec3, uy: Vec3, uz: Vec3, half: Vec3, round_r: f32, is_upper: bool, is_canine: bool, is_molar: bool };
const DentalArchCtx = struct { teeth: [7]ToothDef, is_upper: bool };
const ArchSample = struct { x: f32, z: f32, tx: f32, tz: f32, nx: f32, nz: f32 };

fn dentalArchPt(u: f32, arch_w: f32, arch_len: f32, z_front: f32, arch_exp: f32) ArchSample {
    const a_max: f32 = 1.50;
    const a = u * a_max;
    const x = arch_w * std.math.pow(f32, @max(@sin(a), 1e-6), arch_exp);
    const z = z_front - arch_len * (1.0 - @cos(a));
    const eps: f32 = 0.002;
    const ab = @min(1.0, u + eps) * a_max;
    const aa = @max(0.0, u - eps) * a_max;
    const dx = arch_w * std.math.pow(f32, @max(@sin(ab), 1e-6), arch_exp) - arch_w * std.math.pow(f32, @max(@sin(aa), 1e-6), arch_exp);
    const dz = (z_front - arch_len * (1.0 - @cos(ab))) - (z_front - arch_len * (1.0 - @cos(aa)));
    const inv_l = 1.0 / @max(@sqrt(dx * dx + dz * dz), 1e-6);
    const tx = dx * inv_l;
    const tz = dz * inv_l;
    return .{ .x = x, .z = z, .tx = tx, .tz = tz, .nx = -tz, .nz = tx };
}

fn dentalArchAtArcLen(target_s: f32, arch_w: f32, arch_len: f32, z_front: f32, arch_exp: f32) f32 {
    const steps: usize = 96;
    var acc_s: f32 = 0.0;
    var prev = dentalArchPt(0.0, arch_w, arch_len, z_front, arch_exp);
    for (1..steps + 1) |i| {
        const u = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(steps));
        const cur = dentalArchPt(u, arch_w, arch_len, z_front, arch_exp);
        const seg = @sqrt((cur.x - prev.x) * (cur.x - prev.x) + (cur.z - prev.z) * (cur.z - prev.z));
        if (acc_s + seg >= target_s) {
            const frac = if (seg > 1e-7) std.math.clamp((target_s - acc_s) / seg, 0.0, 1.0) else 0.0;
            const u_prev = @as(f32, @floatFromInt(i - 1)) / @as(f32, @floatFromInt(steps));
            return u_prev + (u - u_prev) * frac;
        }
        acc_s += seg;
        prev = cur;
    }
    return 1.0;
}

const SkullDims = struct { k: f32, sex: f32, st: f32, rob: f32, scale_f: f32, hw: f32, hh: f32, hd: f32, y_chin: f32, y_crown: f32, y_eye: f32, y_nose: f32, y_mouth: f32, h_upper: f32, h_sub: f32, cr_w: f32, z_face: f32, z_occ_back: f32, eye_x: f32, orb_w: f32, orb_h: f32, zyg_w: f32, tmj_x: f32, tmj_y: f32, tmj_z: f32, eam_z: f32, mast_x: f32, mast_y: f32, mast_z: f32, occ_y: f32, occ_z: f32, arch_w_up: f32, arch_len_up: f32, z_inc_up: f32, arch_w_lo: f32, arch_len_lo: f32, z_inc_lo: f32, arch_exp: f32, gonial_x: f32, gonial_y: f32, gonial_z: f32, chin_z: f32 };

fn skullDimsFromSpec(sp: spec.CharSpec) SkullDims {
    const k = sp.height / 1.629;
    const sex = sp.sex;
    const st = sp.stylize_anime;
    const hw = sp.head_w * 0.5;
    const hd = sp.head_d * 0.5;
    const y_crown = sp.yCrown();
    const y_eye = sp.yEye();
    const y_nose = sp.yNose();
    const y_mouth = sp.yMouth();
    const scale_f = std.math.clamp((y_eye - y_mouth) / 0.0632, 0.88, 1.15);
    const scalp = 0.0058 * k * (1.0 - st);
    const cr_w = hw * lerp(0.868, 0.855, st);
    const z_face = lerp(0.002, 0.006, st) + hd * lerp(0.812, 0.720, st) - scalp;
    const orb_h = lerp((0.0170 - 0.0004 * sex) * scale_f, 0.0176 * scale_f, st * 0.60);
    const zyg_w = hw * lerp(lerp(0.807, 0.823, sex), 0.745, st);
    const tmj_y = y_eye - orb_h * lerp(1.06, 0.88, st);
    const occ_z = (-0.022 + 0.008 * st) * k;
    const eam_z = occ_z + lerp(0.0038, 0.0030, st) * k;
    const tmj_z = eam_z + 0.0132 * scale_f;
    const arch_w_up = (0.0272 + 0.0028 * sex) * scale_f * (1.0 - 0.20 * st);
    const arch_len_up = (0.0440 + 0.0012 * sex) * scale_f * (1.0 - 0.18 * st);
    const z_inc_up = z_face - lerp(0.0078, 0.0068, st) * scale_f;
    const y_chin = sp.y_chin + 0.0055 * st;
    return .{ .k = k, .sex = sex, .st = st, .rob = sp.bone_params.robustness, .scale_f = scale_f, .hw = hw, .hh = sp.head_h * 0.5, .hd = hd, .y_chin = y_chin, .y_crown = y_crown, .y_eye = y_eye, .y_nose = y_nose, .y_mouth = y_mouth, .h_upper = y_crown - y_eye, .h_sub = y_nose - y_mouth, .cr_w = cr_w, .z_face = z_face, .z_occ_back = lerp(0.001, 0.006, st) - hd * lerp(0.946, 0.790, st) + scalp, .eye_x = lerp(sp.eye_x * 0.942, sp.eye_x * 0.935, st), .orb_w = lerp((0.0186 + 0.0010 * sex) * scale_f, 0.0200 * scale_f, st * 0.60), .orb_h = orb_h, .zyg_w = zyg_w, .tmj_x = zyg_w * lerp(0.835, 0.720, st), .tmj_y = tmj_y, .tmj_z = tmj_z, .eam_z = eam_z, .mast_x = lerp(cr_w * lerp(0.752, 0.795, sex), sp.neck_rx * 1.15, st), .mast_y = tmj_y - lerp(lerp(0.0240, 0.0298, sex), 0.0145, st) * scale_f, .mast_z = eam_z - lerp(0.0138, 0.0088, st) * scale_f, .occ_y = sp.y_chin + sp.head_h * lerp(0.220, 0.230, st), .occ_z = occ_z, .arch_w_up = arch_w_up, .arch_len_up = arch_len_up, .z_inc_up = z_inc_up, .arch_w_lo = arch_w_up - 0.0018 * scale_f, .arch_len_lo = arch_len_up - 0.0024 * scale_f, .z_inc_lo = z_inc_up - 0.0024 * scale_f, .arch_exp = lerp(0.95, 0.83, sex * (1.0 - 0.5 * st)), .gonial_x = hw * lerp(0.568, 0.445, st) * (0.91 + 0.04 * sex) * (0.88 + 0.14 * sp.jaw_taper) * std.math.clamp(sp.bone_params.jaw_width, 0.70, 1.30), .gonial_y = y_chin + lerp(lerp(0.0335, 0.0250, sex), 0.0245, st) * scale_f, .gonial_z = tmj_z + lerp(lerp(0.0130, 0.0038, sex), 0.0135, st) * scale_f, .chin_z = z_inc_up - 0.0024 * scale_f - (0.0052 - 0.0024 * sex + 0.0016 * st) * scale_f };
}

const CraniumCtx = struct { d: SkullDims, orb_ux: Vec3, orb_uy: Vec3, orb_uz: Vec3, orb_front_c: Vec3, orb_depth: f32, orb_half_xy: [2]f32, orb_r: f32, zyg_pts: [5]Vec3, tl_pts: [5]Vec3, pre_ops: bs.OpBuf(80), post_ops: bs.OpBuf(16) };

fn makeCraniumCtx(d: SkullDims) CraniumCtx {
    const sc = d.scale_f;
    const real_w = 1.0 - d.st;
    const h_upper_b = d.h_upper - lerp(0.0066, 0.0032, d.st) * sc;
    const yaw_o: f32 = 0.14;
    const roll_o: f32 = lerp(-0.150, -0.165, d.sex);
    const orb_ux = Vec3.init(@cos(yaw_o) * @cos(roll_o), @sin(roll_o), -@sin(yaw_o) * @cos(roll_o)).norm();
    const orb_uy = Vec3.init(-@cos(yaw_o) * @sin(roll_o), @cos(roll_o), @sin(yaw_o) * @sin(roll_o)).norm();
    const orb_uz = orb_ux.cross(orb_uy).norm();
    const orb_front_c = Vec3.init(d.eye_x, d.y_eye - 0.0004 * sc, d.z_face + 0.0022 * sc);
    const orb_r = lerp(0.0092, 0.0080, d.sex * (1.0 - 0.5 * d.st)) * sc;
    const orb_half_xy = [2]f32{ @max(d.orb_w * 1.04 - orb_r, 0.0045), @max(d.orb_h * 1.04 - orb_r, 0.0040) };
    var alv_pts: [6]Vec3 = undefined;
    var alv_rw: [6]f32 = undefined;
    var alv_rt: [6]f32 = undefined;
    const alv_y_base = d.y_mouth + lerp(0.0126, 0.0106, d.st) * sc;
    for (0..6) |i| {
        const u = @as(f32, @floatFromInt(i)) / 5.0;
        const ap = dentalArchPt(u, d.arch_w_up * 0.94, d.arch_len_up, d.z_inc_up - 0.0028 * sc, d.arch_exp);
        alv_pts[i] = Vec3.init(ap.x, alv_y_base + 0.0028 * u * u * sc, ap.z);
        alv_rw[i] = lerp(0.0052, 0.0066, @min(1.0, @as(f32, @floatFromInt(i)) / 4.0)) * sc;
        alv_rt[i] = (if (i == 5) @as(f32, 0.0052) else 0.0054) * sc;
    }
    const z_malar_back = d.z_face - 0.022 * sc;
    const zyg_pts = [5]Vec3{ Vec3.init(d.zyg_w * 0.82, d.y_eye - d.orb_h * 1.00, z_malar_back), Vec3.init(d.zyg_w * 0.925, d.y_eye - d.orb_h * 1.03, lerp(z_malar_back, d.tmj_z, 0.34)), Vec3.init(d.zyg_w * lerp(0.970, 0.940, d.st), d.y_eye - d.orb_h * 0.93, lerp(z_malar_back, d.tmj_z, 0.68)), Vec3.init(d.zyg_w * lerp(0.915, 0.815, d.st), d.y_eye - d.orb_h * 0.84, d.tmj_z + 0.003 * sc), Vec3.init(d.zyg_w * lerp(0.815, 0.690, d.st), d.y_eye - d.orb_h * 0.80, d.eam_z - 0.002 * sc) };
    const tl_pts = [5]Vec3{ Vec3.init(d.eye_x + d.orb_w * 0.96, d.y_eye + d.orb_h * 0.94, d.z_face - 0.0165 * sc), Vec3.init(d.cr_w * 0.86, d.y_eye + d.h_upper * 0.34, d.z_face - 0.039 * sc), Vec3.init(d.cr_w * 0.93, d.y_eye + d.h_upper * 0.44, d.eam_z + 0.014 * sc), Vec3.init(d.cr_w * 0.87, d.y_eye + d.h_upper * 0.25, d.eam_z - 0.024 * sc), Vec3.init(d.cr_w * lerp(0.75, 0.56, d.st), d.y_eye - d.orb_h * lerp(0.78, 0.64, d.st), d.mast_z - lerp(0.010, 0.004, d.st) * sc) };
    var b: bs.OpBuf(80) = .{};
    b.ell(.smin, 0.022 * sc, Vec3.init(d.cr_w * lerp(0.46, 0.36, d.st), d.y_eye + h_upper_b * lerp(0.46, 0.35, d.st), d.z_occ_back + d.hd * 0.54), Vec3.init(d.cr_w * lerp(0.54, 0.46, d.st), h_upper_b * lerp(0.39, 0.30, d.st), d.hd * 0.56));
    b.push();
    b.ell(.set, 0, Vec3.init(0, d.y_eye + h_upper_b * lerp(0.30, 0.255, d.sex * real_w), d.z_face - d.hd * 0.380 + lerp(-0.0010, -0.0044, d.sex) * sc * real_w), Vec3.init(d.cr_w * 0.85, h_upper_b * lerp(0.45, 0.425, d.sex * real_w), d.hd * lerp(0.418, 0.402, d.sex * real_w)));
    b.ell(.smin, 0.026 * sc, Vec3.init(0, d.y_eye + h_upper_b * lerp(lerp(0.42, 0.37, d.sex), 0.34, d.st), d.z_face - d.hd * lerp(0.368, 0.432, d.sex)), Vec3.init(d.cr_w * 0.67, h_upper_b * lerp(lerp(0.30, 0.25, d.sex), 0.25, d.st), d.hd * lerp(0.305, 0.265, d.sex)));
    b.pop(.smin, 0.024 * sc);
    const occ_lift = 0.020 * d.st * sc;
    b.ell(.smin, 0.020 * sc, Vec3.init(0, d.y_eye - 0.001 * sc + occ_lift, d.z_occ_back + d.hd * lerp(0.395, 0.36, d.st)), Vec3.init(d.cr_w * lerp(0.82, 0.68, d.st), h_upper_b * lerp(0.425, 0.29, d.st), d.hd * lerp(0.468, 0.370, d.st)));
    b.ell(.smin, 0.014 * sc, Vec3.init(d.cr_w * lerp(0.46, 0.37, d.st), d.tmj_y - 0.001 * sc + 0.012 * d.st * sc, d.eam_z - 0.009 * sc + 0.008 * d.st * sc), Vec3.init(d.cr_w * lerp(0.42, 0.35, d.st), (0.023 - 0.004 * d.st) * sc, (0.034 - 0.006 * d.st) * sc));
    b.ell(.smin, 0.016 * sc, Vec3.init(0, d.occ_y + 0.020 * sc, d.occ_z - 0.015 * sc), Vec3.init(d.cr_w * lerp(0.68, 0.56, d.st), 0.0245 * sc, d.hd * lerp(0.51, 0.41, d.st)));
    b.ell(.sub, 0.012 * sc, Vec3.init(0, d.occ_y - 0.0225 * sc, d.z_occ_back + 0.011 * sc), Vec3.init(d.cr_w * 0.78, 0.020 * sc, 0.042 * sc));
    const nuchal_mid = Vec3.init(d.cr_w * 0.42, d.y_eye - 0.023 * sc + occ_lift, d.z_occ_back + 0.024 * sc);
    const nuchal_lat = Vec3.init(d.mast_x * 1.00, d.tmj_y - 0.010 * sc + occ_lift * 0.6, d.mast_z - 0.011 * sc);
    const r_inion = (0.0032 + 0.0028 * d.sex) * sc * real_w + 0.0020 * d.st * sc;
    const r_nuch = (0.0028 + 0.0016 * d.sex) * sc * real_w + 0.0018 * d.st * sc;
    b.coneGroup(.smin, 0.0095 * sc, 0.006 * sc, &.{ Vec3.init(0, d.y_eye - 0.024 * sc + occ_lift, d.z_occ_back + 0.007 * sc), nuchal_mid, nuchal_lat }, &.{ r_inion, r_nuch, 0.0026 * sc });
    const tf_frame = bs.makeFrame(Vec3.init(0.11, 0.99, -0.09), Vec3.init(0, 0, 1));
    b.ellF(.sub, 0.013 * sc, Vec3.init(d.cr_w * lerp(1.225, 1.32, d.st), d.y_eye + 0.015 * sc, lerp(d.z_face - 0.052 * sc, d.eam_z + 0.024 * sc, 0.35)), tf_frame.ux, tf_frame.uy, tf_frame.uz, Vec3.init(0.0245 * sc, 0.041 * sc, 0.044 * sc));
    b.cone(.smin, 0.0085 * sc, tl_pts[0], Vec3.init(d.cr_w * 0.83, d.y_eye + h_upper_b * 0.34, d.z_face - 0.038 * sc), (0.0038 + 0.0012 * d.sex) * sc, (0.0020 + 0.0010 * d.sex) * sc);
    const brow_boost = (0.0022 * d.sex) * sc * real_w;
    const glabella_p = Vec3.init(0, d.y_eye + d.orb_h + lerp(0.0034, 0.0036, d.sex) * sc, d.z_face - 0.0008 * sc + brow_boost);
    const brow_peak_p = Vec3.init(d.eye_x * 0.84, d.y_eye + d.orb_h + lerp(0.0058, 0.0064, d.sex) * sc, d.z_face - 0.0028 * sc + brow_boost * 0.82);
    const brow_lat_p = Vec3.init(d.eye_x + d.orb_w * 0.98, d.y_eye + d.orb_h * 0.80, d.z_face - 0.0155 * sc);
    b.push();
    b.cone(.set, 0, glabella_p, brow_peak_p, (0.0040 + 0.0032 * d.sex) * sc, (0.0038 + 0.0026 * d.sex) * sc);
    b.cone(.smin, 0.006 * sc, brow_peak_p, brow_lat_p, (0.0038 + 0.0024 * d.sex) * sc, (0.0042 + 0.0016 * d.sex) * sc);
    b.pop(.smin, lerp(0.010, 0.0145, d.sex) * sc);
    const lat_orb_mid = Vec3.init(d.eye_x + d.orb_w * 1.01, d.y_eye - d.orb_h * 0.10, d.z_face - 0.0185 * sc);
    const lat_orb_bot = Vec3.init(d.eye_x + d.orb_w * 1.01, d.y_eye - d.orb_h * 0.92, d.z_face - 0.0185 * sc);
    b.coneGroup(.smin, 0.0065 * sc, 0.003 * sc, &.{ brow_lat_p, lat_orb_mid, lat_orb_bot }, &.{ (0.0048 + 0.0008 * d.sex) * sc, (0.0052 + 0.0008 * d.sex) * sc, (0.0064 + 0.0008 * d.sex) * sc });
    b.push();
    b.ell(.set, 0, Vec3.init(0, d.y_eye - 0.004 * sc, d.z_face - 0.025 * sc), Vec3.init(d.eye_x + d.orb_w * 1.24, d.orb_h * 1.48, 0.028 * sc));
    b.fcap(.min, 0, Vec3.init(d.eye_x + d.orb_w * 1.00, d.y_eye, d.z_face - 0.018 * sc), Vec3.init(d.eye_x + d.orb_w * 0.56, d.y_eye, d.z_face - 0.044 * sc), Vec3.init(1, 0, 0), d.orb_h * 1.15, d.orb_h * 0.90, 0.0046 * sc, 0.0050 * sc);
    b.pop(.smin, 0.008 * sc);
    b.cap(.sub, 0.006 * sc, Vec3.init(d.zyg_w * 0.66, d.y_eye - d.orb_h * 0.72, d.tmj_z + 0.020 * sc), Vec3.init(d.zyg_w * 0.71, d.y_eye - 0.052 * sc, d.tmj_z + 0.024 * sc), 0.0135 * sc);
    b.cone(.smin, 0.008 * sc, Vec3.init(d.eye_x * 0.60, d.y_eye - d.orb_h * 0.64, d.z_face - 0.014 * sc), Vec3.init(d.arch_w_up * 0.58, d.y_mouth + 0.0165 * sc, d.z_inc_up - 0.013 * sc), 0.0152 * sc, 0.0132 * sc);
    b.push();
    b.ell(.set, 0, Vec3.init(0, d.y_mouth + 0.0175 * sc, d.z_inc_up - 0.012 * sc), Vec3.init(d.arch_w_up * 0.72, d.h_sub * 0.36, 0.015 * sc));
    b.cone(.min, 0, Vec3.init(d.arch_w_up * 0.56, d.y_mouth + 0.010 * sc, d.z_inc_up - 0.007 * sc), Vec3.init(d.arch_w_up * 0.54, d.y_nose - 0.001 * sc, d.z_inc_up - 0.009 * sc), 0.0040 * sc, 0.0030 * sc);
    b.pop(.smin, 0.005 * sc);
    b.fcapGroup(.smin, 0.0045 * sc, 0.0, &alv_pts, Vec3.init(0, 1, 0), &alv_rw, &alv_rt);
    b.push();
    b.ell(.set, 0, Vec3.init(0, d.y_mouth + 0.0195 * sc, d.z_inc_up - d.arch_len_up * 0.56), Vec3.init(d.arch_w_up * 0.86, 0.0042 * sc, d.arch_len_up * 0.52));
    b.fcap(.min, 0, Vec3.init(d.arch_w_up * 0.56, d.y_eye - 0.024 * sc, d.z_inc_up - d.arch_len_up - 0.005 * sc), Vec3.init(d.arch_w_up * 0.60, d.y_mouth + 0.013 * sc, d.z_inc_up - d.arch_len_up - 0.003 * sc), Vec3.init(1, 0, 0), 0.0080 * sc, 0.0065 * sc, 0.0030 * sc, 0.0026 * sc);
    b.pop(.smin, 0.004 * sc);
    const malar_frame = bs.makeFrame(Vec3.init(-0.14, 0.97, 0.18).norm(), Vec3.init(0.56, 0.0, 0.83));
    const malar_c = Vec3.init(lerp((d.eye_x + d.orb_w) * 0.88, d.zyg_w * 0.80, 0.44), d.y_eye - d.orb_h * 0.96, d.z_face - 0.0185 * sc);
    const malar_rad = Vec3.init((0.0098 + 0.0018 * d.sex) * sc, (0.0102 + 0.0016 * d.sex) * sc, (0.0084 + 0.0008 * d.sex) * sc);
    const infra_med = Vec3.init(d.eye_x * 0.54, d.y_eye - d.orb_h * 1.06, d.z_face - 0.003 * sc);
    const z_h = [5]f32{ 0.0076, 0.0059, 0.0055, 0.0051, 0.0046 };
    const z_t = [5]f32{ 0.0037, 0.0031, 0.0030, 0.0034, 0.0034 };
    const arch_sex_h = 1.0 + 0.10 * d.sex;
    var zyg_rw: [5]f32 = undefined;
    var zyg_rt: [5]f32 = undefined;
    for (0..5) |i| {
        zyg_rw[i] = z_h[i] * arch_sex_h * sc;
        zyg_rt[i] = z_t[i] * sc;
    }
    b.push();
    b.ellF(.set, 0, malar_c, malar_frame.ux, malar_frame.uy, malar_frame.uz, malar_rad);
    b.push();
    b.cone(.set, 0, malar_c.add(Vec3.init(-0.002 * sc, 0.002 * sc, 0.002 * sc)), infra_med, 0.0052 * sc, 0.0044 * sc);
    b.fcap(.smin, 0.0050 * sc, malar_c.add(Vec3.init(-0.002 * sc, -0.003 * sc, -0.001 * sc)), alv_pts[3].add(Vec3.init(0, 0.005 * sc, 0)), Vec3.init(0.35, 0.0, 0.94), 0.0066 * sc, 0.0054 * sc, 0.0044 * sc, 0.0040 * sc);
    b.pop(.smin, 0.0062 * sc);
    b.push();
    for (0..4) |i| b.fcap(if (i == 0) .set else .smin, if (i == 0) 0 else 0.0034 * sc, zyg_pts[i], zyg_pts[i + 1], Vec3.init(1, 0, 0), zyg_rw[i], zyg_rw[i + 1], zyg_rt[i], zyg_rt[i + 1]);
    b.cone(.smin, 0.0048 * sc, lat_orb_bot, zyg_pts[1], 0.0056 * sc, 0.0046 * sc);
    b.pop(.smin, 0.0060 * sc);
    b.pop(.smin, 0.0054 * sc);
    if (d.st < 0.85) b.cone(.smin, 0.0065 * sc, zyg_pts[4], tl_pts[4], 0.0036 * real_w * sc + 0.0014 * sc, 0.0024 * real_w * sc + 0.0010 * sc);
    const mast_top = Vec3.init(d.mast_x * lerp(1.06, 0.92, d.st), d.tmj_y - 0.002 * sc, d.mast_z - 0.001 * sc);
    const mast_mid = Vec3.init(d.mast_x * lerp(0.99, 0.88, d.st), lerp(d.tmj_y, d.mast_y, 0.54), d.mast_z + 0.0020 * sc);
    const mast_tip = Vec3.init(d.mast_x * lerp(0.86, 0.82, d.st), d.mast_y - (0.0038 + 0.0026 * d.sex) * sc * real_w, d.mast_z + 0.0062 * sc);
    const r_m0 = (0.0082 + 0.0028 * d.sex - 0.0030 * d.st) * sc;
    const r_m1 = (0.0062 + 0.0022 * d.sex - 0.0024 * d.st) * sc;
    const r_m2 = (0.0032 + 0.0015 * d.sex - 0.0012 * d.st) * sc;
    b.push();
    b.cone(.set, 0, mast_top, mast_mid, r_m0, r_m1);
    b.push();
    b.cone(.set, 0, mast_mid, mast_tip, r_m1, r_m2);
    b.ell(.min, 0, Vec3.init(d.zyg_w * lerp(0.76, 0.62, d.st), d.tmj_y - 0.0058 * sc, d.eam_z + 0.001 * sc), Vec3.init(0.0054 * sc, 0.0048 * sc, 0.0050 * sc));
    b.pop(.smin, 0.0036 * sc);
    b.pop(.smin, 0.0045 * sc);
    const male_bone = (1.0 + 0.14 * d.sex) * std.math.clamp(d.rob, 0.65, 1.50);
    const oc_frame = bs.makeFrame(Vec3.init(0, 1, 0), Vec3.init(-0.32, 0, 0.95));
    b.ellF(.smin, 0.0052 * sc, Vec3.init(0.0138 * d.k * male_bone, d.occ_y + 0.0064 * sc, d.occ_z + 0.0010 * d.k), oc_frame.ux, oc_frame.uy, oc_frame.uz, Vec3.init(0.0056 * sc, 0.0058 * sc, 0.0098 * sc));
    const nasion_p = Vec3.init(0, d.y_eye + 0.0056 * sc, d.z_face - 0.0038 * sc);
    const rhinion_p = Vec3.init(0, d.y_nose + 0.0190 * sc, d.z_face + (0.0050 + 0.0008 * d.sex) * sc);
    const nasal_frame = bs.makeFrame(rhinion_p.sub(nasion_p).norm(), Vec3.init(0.68, 0.0, 0.73));
    const nasal_len = bs.vecLen(rhinion_p.sub(nasion_p));
    b.push();
    b.boxF(.set, 0, nasion_p.add(rhinion_p).mul(0.5).add(Vec3.init(0.0028 * sc, 0.0, -0.0020 * sc)), nasal_frame.ux, nasal_frame.uy, nasal_frame.uz, Vec3.init(0.0038 * sc, nasal_len * 0.50, 0.0014 * sc), 0.0015 * sc);
    b.cone(.smin, 0.0022 * sc, Vec3.init(0.0042 * sc, d.y_eye + 0.0035 * sc, d.z_face - 0.0054 * sc), Vec3.init(0.0090 * sc, d.y_nose + 0.0015 * sc, d.z_face - 0.0036 * sc), 0.0038 * sc, 0.0040 * sc);
    b.pop(.smin, 0.0036 * sc);
    b.ell(.sub, 0.0028 * sc, Vec3.init(0, d.y_eye + 0.0078 * sc, d.z_face + (0.0044 + 0.0008 * d.sex) * sc), Vec3.init(0.0072 * sc, 0.0040 * sc, 0.0056 * sc));
    var p_ops: bs.OpBuf(16) = .{};
    p_ops.ellBatch(.sub, &.{ 0.0055 * sc, 0.0065 * sc, 0.0035 * sc, 0.0022 * sc, 0.0022 * sc }, &.{ Vec3.init(d.eye_x * 0.88, d.y_nose - 0.0032 * sc, d.z_face + 0.0025 * sc), Vec3.init(d.zyg_w * 0.84, d.y_mouth + 0.0050 * sc, d.z_face - 0.024 * sc), Vec3.init(0, d.y_mouth + 0.0035 * sc, d.z_inc_up - d.arch_len_up * 0.58), Vec3.init(0, d.y_mouth - 0.0032 * sc, d.z_inc_up - 0.018 * sc), Vec3.init(0, d.occ_y + 0.005 * sc, d.occ_z - 0.008 * sc) }, &.{ Vec3.init(0.0115 * sc, 0.0096 * sc, 0.0095 * sc), Vec3.init(0.0150 * sc, 0.0140 * sc, 0.0160 * sc), Vec3.init(d.arch_w_up * 0.72, 0.0145 * sc, d.arch_len_up * 0.56), Vec3.init(d.arch_w_up * 1.12, 0.0114 * sc, d.arch_len_up * 0.65), Vec3.init(0.0114 * sc, 0.0175 * sc, 0.0148 * sc) });
    p_ops.cap(.sub, 0.0016 * sc, Vec3.init(d.zyg_w * 1.05, d.tmj_y - 0.0012 * sc, d.eam_z), Vec3.init(d.zyg_w * 0.48, d.tmj_y - 0.0012 * sc, d.eam_z), 0.0044 * sc);
    p_ops.ell(.sub, 0.0020 * sc, Vec3.init(d.tmj_x - 0.0028 * sc, d.tmj_y - 0.0030 * sc, d.tmj_z), Vec3.init(0.0102 * sc, 0.0052 * sc, 0.0064 * sc));
    p_ops.cap(.sub, 0.0026 * sc, Vec3.init(d.mast_x * 0.68, d.mast_y - 0.001 * sc, d.mast_z - 0.008 * sc), Vec3.init(d.mast_x * 0.68, d.mast_y + 0.003 * sc, d.mast_z + 0.007 * sc), (0.0042 - 0.0014 * d.st) * sc);
    p_ops.push();
    p_ops.box(.set, 0, Vec3.init(0, d.y_nose + 0.0012 * sc, d.z_face - 0.0235 * sc), Vec3.init(0.00025 * sc, 0.0110 * sc, 0.0145 * sc), 0.00085 * sc);
    p_ops.cone(.min, 0, Vec3.init(0, d.y_nose - 0.0080 * sc, d.z_face - 0.0085 * sc), Vec3.init(0, d.y_nose - 0.0086 * sc, d.z_face - 0.0026 * sc), 0.0020 * sc, 0.0011 * sc);
    p_ops.pop(.smin, 0.0014 * sc);
    return .{ .d = d, .orb_ux = orb_ux, .orb_uy = orb_uy, .orb_uz = orb_uz, .orb_front_c = orb_front_c, .orb_depth = 0.052 * sc, .orb_half_xy = orb_half_xy, .orb_r = orb_r, .zyg_pts = zyg_pts, .tl_pts = tl_pts, .pre_ops = b, .post_ops = p_ops };
}

fn evalCranium(c: *const CraniumCtx, p_in: Vec3) f32 {
    const d = c.d;
    const sc = d.scale_f;
    const p = Vec3.init(@abs(p_in.x), p_in.y, p_in.z);
    const real_w = 1.0 - d.st;
    const h_upper_b = d.h_upper - lerp(0.0066, 0.0032, d.st) * sc;
    const x_taper = 1.0 + 0.072 * bs.smoothstep(-0.015, 0.075, p.z) + lerp(0.032, 0.068, d.st) * bs.smoothstep(d.y_eye + 0.015, d.y_eye - 0.048, p.y);
    var res = bs.sdEllipsoid(Vec3.init(p.x * x_taper, p.y, p.z), Vec3.init(0, d.y_eye + h_upper_b * lerp(0.382, 0.348, d.st), lerp(d.z_occ_back, d.z_face, lerp(0.440, 0.422, d.sex * real_w))), Vec3.init(d.cr_w * 0.990, h_upper_b * lerp(0.614, 0.556, d.st), (d.z_face - d.z_occ_back) * 0.514)) * 0.92;
    res = bs.evalSdfOps(c.pre_ops.slice(), res, p);
    {
        const rel = p.sub(c.orb_front_c);
        const lz = rel.dot(c.orb_uz);
        const depth_t = std.math.clamp(-lz / c.orb_depth, 0.0, 1.0);
        const shrink = lerp(1.0, 0.24, depth_t * depth_t * 0.35 + depth_t * 0.65);
        const inv_s = 1.0 / @max(shrink, 0.22);
        const se_a = c.orb_half_xy[0] + c.orb_r;
        const se_b = c.orb_half_xy[1] + c.orb_r;
        const se_n: f32 = lerp(2.5, 2.9, d.sex);
        const se = std.math.pow(f32, std.math.pow(f32, @abs((rel.dot(c.orb_ux) + depth_t * 0.015 * sc) * inv_s) / se_a, se_n) + std.math.pow(f32, @abs((rel.dot(c.orb_uy) - depth_t * 0.002 * sc) * inv_s) / se_b, se_n), 1.0 / se_n) - 1.0;
        res = bs.sdSub(res, @max(se * @min(se_a, se_b), @abs(lz + c.orb_depth * 0.5) - c.orb_depth * 0.5) * shrink, lerp(0.0016, 0.0025, d.sex) * sc);
    }
    res = bs.sdSub(res, bs.sdCapsule(p, Vec3.init(d.eye_x * 0.68, d.y_eye + d.orb_h + 0.0005 * sc, d.z_face + 0.004 * sc), Vec3.init(d.eye_x * 0.68, d.y_eye + d.orb_h + 0.0005 * sc, d.z_face - 0.004 * sc), 0.0011 * sc), 0.0010 * sc);
    const piri_w = (0.0118 + 0.0006 * d.sex) * sc * (1.0 - 0.12 * d.st);
    const piri_yc = d.y_nose - 0.0010 * sc;
    const pq = Vec3.init(p.x, p.y, 0);
    var d_piri2 = bs.smin(bs.sdEllipsoid(pq, Vec3.init(0, piri_yc, 0), Vec3.init(piri_w, piri_w * 0.92, 1.0)), bs.sdRoundCone(pq, Vec3.init(0, piri_yc + 0.002 * sc, 0), Vec3.init(0, d.y_nose + 0.0195 * sc, 0), piri_w * 0.80, 0.0016 * sc), 0.004 * sc);
    d_piri2 = bs.smax(d_piri2, (d.y_nose - 0.0085 * sc) - p.y, 0.003 * sc);
    res = bs.sdSub(res, bs.smax(d_piri2, @max(p.z - (d.z_face + 0.014 * sc), (d.z_face - 0.050 * sc) - p.z), 0.002 * sc), 0.0016 * sc);
    return bs.evalSdfOps(c.post_ops.slice(), res, p);
}

const MandibleCtx = struct { coronoid_tip: Vec3, body_lat: Vec3, ops: bs.OpBuf(52) };

fn makeMandibleCtx(d: SkullDims) MandibleCtx {
    const sc = d.scale_f;
    const real_w = 1.0 - d.st;
    const y_base = d.y_chin + lerp(0.0115, 0.0086, d.st) * sc;
    const body_pts = [6]Vec3{ Vec3.init(0.0, y_base, d.chin_z - 0.0012 * sc), Vec3.init(lerp(d.arch_w_lo * 0.36, d.arch_w_lo * 0.64, d.sex * real_w), y_base + lerp(0.0018, 0.0002, d.sex) * sc, lerp(d.chin_z - 0.0012 * sc, d.gonial_z, lerp(0.11, 0.08, d.sex))), Vec3.init(d.arch_w_lo * lerp(0.92, 1.04, d.sex), lerp(y_base + 0.0018 * sc, d.gonial_y, lerp(0.32, 0.22, d.sex * real_w)), lerp(d.chin_z, d.gonial_z, 0.42)), Vec3.init(lerp(d.arch_w_lo * 1.00, d.gonial_x * 0.94, 0.62), lerp(y_base + 0.0020 * sc, d.gonial_y, lerp(0.74, 0.68, d.sex * real_w)) + (0.0010 * real_w) * sc, lerp(d.chin_z, d.gonial_z, 0.70)), Vec3.init(d.gonial_x * lerp(0.95, 0.99, d.sex), d.gonial_y - 0.0014 * sc, lerp(d.chin_z, d.gonial_z, 0.88)), Vec3.init(d.gonial_x, d.gonial_y + 0.0046 * sc, d.gonial_z - 0.0015 * sc) };
    var alv_pts: [5]Vec3 = undefined;
    const y_alv_lo = d.y_mouth - lerp(0.0124, 0.0104, d.st) * sc;
    for (0..5) |i| {
        const u = @as(f32, @floatFromInt(i)) / 4.0;
        const ap = dentalArchPt(u, d.arch_w_lo * 0.94, d.arch_len_lo, d.z_inc_lo - 0.0022 * sc, d.arch_exp);
        alv_pts[i] = Vec3.init(ap.x, y_alv_lo + 0.0028 * u * u * sc, ap.z);
    }
    const cond_x = d.tmj_x - 0.0036 * sc;
    const condyle_c = Vec3.init(cond_x, d.tmj_y - 0.0030 * sc, d.tmj_z);
    const condyle_neck_mid = Vec3.init(lerp(d.gonial_x, cond_x + 0.0018 * sc, 0.78), d.tmj_y - 0.0112 * sc, d.tmj_z - 0.0008 * sc);
    const condyle_neck_bot = Vec3.init(lerp(d.gonial_x, cond_x + 0.0018 * sc, 0.50), lerp(d.gonial_y, d.tmj_y, 0.54), lerp(d.gonial_z, d.tmj_z, 0.52) - 0.0008 * sc);
    const retromolar_pt = Vec3.init(lerp(alv_pts[4].x, d.gonial_x, 0.66), d.y_mouth - 0.0040 * sc, @max(alv_pts[4].z - 0.0005 * sc, d.gonial_z + 0.008 * sc));
    const cor_x = @min(lerp(cond_x * 0.94, lerp(retromolar_pt.x, cond_x, 0.65), d.st), d.zyg_w * 0.71);
    const coronoid_tip = Vec3.init(cor_x, d.tmj_y + lerp(0.0014, -0.0015, d.st) * sc, d.tmj_z + lerp(0.0258, 0.0215, d.st) * sc);
    const coronoid_ant_mid = Vec3.init(lerp(retromolar_pt.x, cor_x, 0.56), lerp(retromolar_pt.y, coronoid_tip.y, 0.50), lerp(retromolar_pt.z, coronoid_tip.z, 0.44) + 0.0024 * sc);
    const notch_floor = Vec3.init(lerp(cor_x, condyle_neck_mid.x, 0.50), lerp(d.tmj_y - 0.0150 * sc, lerp(d.gonial_y, d.tmj_y, 0.58), d.st), d.tmj_z + lerp(0.0130, 0.0110, d.st) * sc);
    var b: bs.OpBuf(52) = .{};
    const body_h_sex = lerp(1.0 + 0.14 * d.sex, 0.78, d.st);
    const body_t_sex = lerp(1.0 + 0.12 * d.sex, 0.92, d.st);
    for (0..5) |i| {
        const t0 = @as(f32, @floatFromInt(i)) / 5.0;
        const t1 = @as(f32, @floatFromInt(i + 1)) / 5.0;
        const mid_p = body_pts[i].add(body_pts[i + 1]).mul(0.5);
        b.fcap(if (i == 0) .set else .smin, if (i == 0) 0 else 0.0055 * sc, body_pts[i], body_pts[i + 1], Vec3.init(mid_p.x, 0, mid_p.z - d.gonial_z + 0.004 * sc).norm(), lerp(0.0108, 0.0080, t0) * body_h_sex * sc, lerp(0.0108, 0.0080, t1) * body_h_sex * sc, lerp(0.0052, 0.0038, t0) * body_t_sex * sc, lerp(0.0052, 0.0038, t1) * body_t_sex * sc);
    }
    b.fcapGroup(.smin, 0.0052 * sc, 0.0, &alv_pts, Vec3.init(0, 1, 0), &@as([5]f32, @splat(0.0046 * sc)), &@as([5]f32, @splat(0.0050 * sc)));
    for (b.ops[b.len - 5 .. b.len - 1]) |*op| {
        op.r[1] = 0.0052 * sc;
        op.r[3] = 0.0048 * sc;
    }
    const chin_proj = lerp(-0.0008, 0.0020, d.sex * real_w) * sc;
    const chin_p0 = Vec3.init(0, d.y_chin + 0.0102 * sc, d.chin_z + chin_proj);
    const chin_p1 = Vec3.init(lerp(0.0034, 0.0136, d.sex * real_w) * sc * (1.0 - 0.14 * d.st), d.y_chin + lerp(0.0114, 0.0098, d.sex) * sc, d.chin_z + chin_proj * 0.45 - 0.0014 * sc);
    b.push();
    b.cone(.set, 0, chin_p0, chin_p1, (0.0044 + 0.0020 * d.sex) * sc, (0.0034 + 0.0024 * d.sex) * sc);
    b.cone(.smin, 0.004 * sc, chin_p0, Vec3.init(0, d.y_chin + 0.0176 * sc, d.chin_z - 0.0004 * sc), (0.0042 + 0.0016 * d.sex) * sc, 0.0034 * sc);
    b.pop(.smin, 0.0074 * sc);
    const ramus_ht = (0.0042 + 0.0005 * d.sex + 0.0010 * d.st) * sc;
    const gonial_corner = body_pts[5];
    b.push();
    b.tri(.set, 0, gonial_corner, retromolar_pt, condyle_neck_mid, ramus_ht);
    b.tri(.smin, 0.0060 * sc, body_pts[4], retromolar_pt, condyle_neck_bot, ramus_ht * 0.98);
    b.push();
    b.tri(.set, 0, gonial_corner, retromolar_pt, notch_floor, ramus_ht * 0.98);
    b.tri(.smin, 0.0050 * sc, retromolar_pt, coronoid_tip, notch_floor, ramus_ht * 0.80);
    b.pop(.smin, 0.0056 * sc);
    b.push();
    b.cone(.set, 0, gonial_corner, condyle_neck_bot, (0.0039 + 0.0008 * d.sex) * sc, (0.0036 + 0.0005 * d.sex) * sc);
    b.cone(.min, 0, condyle_neck_bot, condyle_neck_mid, (0.0036 + 0.0005 * d.sex) * sc, 0.0031 * sc);
    b.push();
    b.cone(.set, 0, coronoid_tip, coronoid_ant_mid, 0.0019 * sc, 0.0034 * sc);
    b.cone(.min, 0, coronoid_ant_mid, retromolar_pt, 0.0034 * sc, 0.0042 * sc);
    b.push();
    b.cone(.set, 0, retromolar_pt, body_pts[2].add(Vec3.init(0.0012 * sc, 0.0055 * sc, 0.001 * sc)), 0.0040 * sc, 0.0032 * sc);
    b.fcap(.min, 0, alv_pts[4], body_pts[4].add(Vec3.init(0, 0.008 * sc, 0.004 * sc)), Vec3.init(1, 0, 0), 0.0094 * sc, 0.0096 * sc, 0.0040 * sc, 0.0038 * sc);
    b.pop(.smin, 0.0045 * sc);
    b.pop(.smin, 0.0052 * sc);
    b.pop(.smin, 0.0062 * sc);
    b.pop(.smin, 0.0082 * sc);
    if (d.sex > 0.1 and real_w > 0.05) b.ell(.smin, 0.006 * sc, gonial_corner.add(Vec3.init(0.0016 * d.sex * sc, 0.0010 * sc, 0.0035 * sc)), Vec3.init(0.0042 * sc, 0.0085 * sc, 0.0080 * sc));
    b.push();
    b.cone(.set, 0, condyle_neck_mid, condyle_c, 0.0031 * sc, 0.0029 * sc);
    b.ell(.smin, 0.0022 * sc, condyle_c, Vec3.init(0.0068 * sc, 0.0036 * sc, 0.0039 * sc));
    b.pop(.smin, 0.0034 * sc);
    const notch_y = lerp(d.tmj_y - 0.0042 * sc, d.tmj_y - 0.0025 * sc, d.st);
    const notch_z = d.tmj_z + lerp(0.0128, 0.0108, d.st) * sc;
    b.cap(.sub, 0.0024 * sc, Vec3.init(cor_x - 0.016 * sc, notch_y, notch_z), Vec3.init(d.tmj_x + 0.016 * sc, notch_y, notch_z), lerp(0.0096, 0.0072, d.st) * sc);
    b.cap(.sub, 0.0044 * sc, Vec3.init(cor_x - 0.016 * sc, d.y_mouth + 0.0074 * sc, retromolar_pt.z + 0.0148 * sc), Vec3.init(d.tmj_x + 0.016 * sc, d.y_mouth + 0.0074 * sc, retromolar_pt.z + 0.0148 * sc), lerp(0.0074, 0.0054, d.st) * sc);
    b.ell(.sub, lerp(0.0050, 0.0038, d.sex) * sc, Vec3.init(0, d.y_chin + 0.0226 * sc, d.chin_z + (0.0072 + 0.0014 * d.sex) * sc), Vec3.init(lerp(0.0135, 0.0190, d.sex) * sc, lerp(0.0042, 0.0052, d.sex) * sc, lerp(0.0050, 0.0066, d.sex) * sc));
    b.cap(.sub, 0.0010 * sc, Vec3.init(d.arch_w_lo * 0.78, d.y_chin + 0.0200 * sc, d.chin_z - 0.0145 * sc), Vec3.init(d.arch_w_lo * 1.08, d.y_chin + 0.0200 * sc, d.chin_z - 0.0105 * sc), 0.0014 * sc);
    b.plane(.smax, 0.0042 * sc, Vec3.init(0, d.y_chin + 0.0038 * sc, 0), Vec3.init(0, -1, 0));
    return .{ .coronoid_tip = coronoid_tip, .body_lat = body_pts[4], .ops = b };
}

fn evalMandible(c: *const MandibleCtx, p_in: Vec3) f32 {
    return bs.evalSdfOps(c.ops.slice(), 1e6, Vec3.init(@abs(p_in.x), p_in.y, p_in.z));
}

fn makeDentalArchCtx(d: SkullDims, is_upper: bool) DentalArchCtx {
    const sc = d.scale_f;
    const arch_w = if (is_upper) d.arch_w_up else d.arch_w_lo;
    const arch_len = if (is_upper) d.arch_len_up else d.arch_len_lo;
    const z_front = if (is_upper) d.z_inc_up else d.z_inc_lo;
    const hw_arr = if (is_upper) [7]f32{ 0.0040, 0.0032, 0.0036, 0.0034, 0.0033, 0.0047, 0.0043 } else [7]f32{ 0.0027, 0.0029, 0.0033, 0.0034, 0.0034, 0.0048, 0.0044 };
    const hh_arr = if (is_upper) [7]f32{ 0.0070, 0.0064, 0.0071, 0.0060, 0.0056, 0.0054, 0.0051 } else [7]f32{ 0.0064, 0.0064, 0.0069, 0.0060, 0.0057, 0.0054, 0.0051 };
    const ht_arr = if (is_upper) [7]f32{ 0.0026, 0.0025, 0.0032, 0.0037, 0.0038, 0.0046, 0.0044 } else [7]f32{ 0.0024, 0.0024, 0.0030, 0.0035, 0.0036, 0.0045, 0.0043 };
    var teeth: [7]ToothDef = undefined;
    var acc_s: f32 = 0.0002 * sc;
    const tooth_st = 1.0 - 0.16 * d.st;
    const r = 0.0014 * sc * (1.0 - 0.12 * d.st);
    for (0..7) |i| {
        const tw = hw_arr[i] * sc * tooth_st;
        const th = hh_arr[i] * sc * tooth_st;
        const tt = ht_arr[i] * sc * tooth_st;
        const u = dentalArchAtArcLen(acc_s + tw, arch_w, arch_len, z_front, d.arch_exp);
        acc_s += tw * 2.03;
        const ap = dentalArchPt(u, arch_w, arch_len, z_front, d.arch_exp);
        const spee = (0.0026 * u * u - 0.0006 * u) * sc;
        const bite_y = if (is_upper) d.y_mouth - 0.0014 * sc + spee + (if (i == 1) @as(f32, 0.0005) * sc else 0.0) - (if (i == 2) @as(f32, 0.0005) * sc else 0.0) else d.y_mouth + (if (i < 3) @as(f32, 0.0009) * sc else -0.0004 * sc) + spee;
        const ux = Vec3.init(ap.tx, 0, ap.tz).norm();
        const uy = Vec3.init(ap.nx, if (is_upper) -@as(f32, if (i < 2) (if (is_upper) 0.12 else 0.07) else 0.02) else @as(f32, if (i < 2) (if (is_upper) 0.12 else 0.07) else 0.02), ap.nz).norm().cross(ux).norm();
        teeth[i] = .{ .center = Vec3.init(ap.x - ap.nx * tt * 0.82, if (is_upper) bite_y + th else bite_y - th, ap.z - ap.nz * tt * 0.82), .ux = ux, .uy = uy, .uz = ux.cross(uy).norm(), .half = Vec3.init(@max(tw - r, 0.0006), @max(th - r, 0.0015), @max(tt - r, 0.0006)), .round_r = r, .is_upper = is_upper, .is_canine = (i == 2), .is_molar = (i >= 5) };
    }
    return .{ .teeth = teeth, .is_upper = is_upper };
}

fn evalDentalArch(c: DentalArchCtx, p_in: Vec3) f32 {
    const p = Vec3.init(@abs(p_in.x), p_in.y, p_in.z);
    var res: f32 = 1e6;
    for (c.teeth) |t| {
        const rel = p.sub(t.center);
        const lx = rel.dot(t.ux);
        const ly = rel.dot(t.uy);
        const v_bite = std.math.clamp((if (t.is_upper) -ly else ly) / @max(t.half.y + t.round_r, 1e-4), -1.0, 1.0);
        const cerv = 1.0 + 0.18 * bs.smoothstep(0.10, -0.85, v_bite);
        const cusp = if (t.is_canine) 1.0 + 0.36 * bs.smoothstep(0.42, 1.0, v_bite) else 1.0;
        const thick = if (t.is_molar) 1.0 else 1.0 + 0.42 * bs.smoothstep(0.15, 1.0, v_bite);
        const u_norm = std.math.clamp(lx / @max(t.half.x + t.round_r, 1e-4), -1.0, 1.0);
        const lp = Vec3.init(lx * cerv * cusp, ly, (rel.dot(t.uz) + 0.00072 * u_norm * u_norm) * thick);
        res = @min(res, bs.sdRoundBox(lp, Vec3{}, t.half, t.round_r) * 0.86);
    }
    return res;
}

pub fn basionY(sp: spec.CharSpec) f32 {
    return skullDimsFromSpec(sp).occ_y;
}

fn scanEdge(ctx: anytype, comptime evalFn: anytype, from: Vec3, dir: Vec3, max_d: f32) f32 {
    var t: f32 = 0.0;
    while (t < max_d) : (t += 0.00025) {
        if (evalFn(ctx, from.add(dir.mul(t))) < 0.0) return t;
    }
    return max_d;
}

fn scanSpan(ctx: anytype, comptime evalFn: anytype, p: Vec3, dir: Vec3, max_d: f32) f32 {
    return scanEdge(ctx, evalFn, p, dir, max_d) + scanEdge(ctx, evalFn, p, dir.mul(-1.0), max_d);
}

fn scanOuter(ctx: anytype, comptime evalFn: anytype, outside: Vec3, dir: Vec3, max_d: f32) f32 {
    const t = scanEdge(ctx, evalFn, outside, dir, max_d);
    return if (t >= max_d) -1e3 else outside.add(dir.mul(t)).dot(dir.mul(-1.0));
}

fn scanMaxX(ctx: anytype, comptime evalFn: anytype, y0: f32, y1: f32, dy: f32, z0: f32, z1: f32, dz: f32) f32 {
    var best: f32 = 0;
    var y = y0;
    while (y < y1) : (y += dy) {
        var z = z0;
        while (z < z1) : (z += dz) best = @max(best, scanOuter(ctx, evalFn, Vec3.init(0.2, y, z), Vec3.init(-1, 0, 0), 0.2));
    }
    return best;
}

pub fn printCraniometry(sp: spec.CharSpec) void {
    const d = skullDimsFromSpec(sp);
    const c = makeCraniumCtx(d);
    const m = makeMandibleCtx(d);
    const mm = 1000.0;
    const out = std.debug.print;
    var len_max: f32 = 0;
    var g_front: f32 = -1e3;
    var op_back: f32 = -1e3;
    var br_max: f32 = 0;
    var vertex: f32 = -1e3;
    var y = d.y_eye - 0.004;
    while (y < d.y_crown + 0.01) : (y += 0.002) {
        const zf = scanOuter(&c, evalCranium, Vec3.init(0, y, 0.25), Vec3.init(0, 0, -1), 0.5);
        const zb = scanOuter(&c, evalCranium, Vec3.init(0, y, -0.25), Vec3.init(0, 0, 1), 0.5);
        if (zf > -1e2 and zb > -1e2) len_max = @max(len_max, zf + zb);
        g_front = @max(g_front, zf);
        op_back = @max(op_back, zb);
        if (y > d.tmj_y + 0.012) {
            var z = d.z_occ_back;
            while (z < d.z_face) : (z += 0.003) br_max = @max(br_max, scanOuter(&c, evalCranium, Vec3.init(0.2, y, z), Vec3.init(-1, 0, 0), 0.2));
        }
    }
    var zv = d.z_occ_back;
    while (zv < d.z_face) : (zv += 0.002) vertex = @max(vertex, scanOuter(&c, evalCranium, Vec3.init(0, 0.5 + d.y_crown, zv), Vec3.init(0, -1, 0), 0.6));
    const bizyg = scanMaxX(&c, evalCranium, d.y_eye - d.orb_h * 1.3, d.y_eye - d.orb_h * 0.5, 0.0015, d.tmj_z, d.z_face - 0.010, 0.002);
    const oc = c.orb_front_c.add(c.orb_uz.mul(-0.012));
    const o_depth = scanEdge(&c, evalCranium, c.orb_front_c.add(c.orb_uz.mul(0.004)), c.orb_uz.mul(-1.0), 0.08) - 0.004;
    const pc = Vec3.init(0.0035, d.y_nose + 0.004, d.z_face - 0.008);
    const p_half = scanEdge(&c, evalCranium, pc, Vec3.init(1, 0, 0), 0.04) + pc.x;
    const bigon = scanMaxX(&m, evalMandible, d.gonial_y - 0.008, d.gonial_y + 0.010, 0.001, d.gonial_z - 0.010, d.gonial_z + 0.012, 0.0015);
    var ramus_min: f32 = 1e3;
    var yr = lerp(d.gonial_y, d.tmj_y, 0.35);
    while (yr < lerp(d.gonial_y, d.tmj_y, 0.70)) : (yr += 0.002) {
        var zmin: f32 = 1e3;
        var zmax: f32 = -1e3;
        var z = d.tmj_z - 0.015;
        while (z < d.tmj_z + 0.050) : (z += 0.0005) {
            var x = d.gonial_x * 0.75;
            while (x < d.gonial_x * 1.15) : (x += 0.0008) {
                if (evalMandible(&m, Vec3.init(x, yr, z)) < 0.0) {
                    zmin = @min(zmin, z);
                    zmax = @max(zmax, z);
                    break;
                }
            }
        }
        if (zmax > zmin) ramus_min = @min(ramus_min, zmax - zmin);
    }
    out("{{\"skull\":\"{s}\",\"cranial_len\":{d:.1},\"cranial_breadth\":{d:.1},\"vertex_over_basion\":{d:.1},\"bizygomatic\":{d:.1},", .{ sp.name, len_max * mm, br_max * 2 * mm, (vertex - d.occ_y) * mm, bizyg * 2 * mm });
    out("\"orbit_w\":{d:.1},\"orbit_h\":{d:.1},\"orbit_depth\":{d:.1},\"piriform_w\":{d:.1},\"piriform_h\":{d:.1},", .{ scanSpan(&c, evalCranium, oc, c.orb_ux, 0.05) * mm, scanSpan(&c, evalCranium, oc, c.orb_uy, 0.05) * mm, o_depth * mm, p_half * 2 * mm, scanSpan(&c, evalCranium, pc, Vec3.init(0, 1, 0), 0.05) * mm });
    out("\"bigonial\":{d:.1},\"ramus_min\":{d:.1},\"upper_face_h\":{d:.1},\"voxel\":{d:.2},", .{ bigon * 2 * mm, ramus_min * mm, ((d.y_eye + 0.0056 * d.scale_f) - (d.y_mouth + 0.011 * d.scale_f)) * mm, (2.0 * (@max(d.cr_w, d.zyg_w) + 0.012 * d.scale_f)) / 80.0 * mm });
    out("\"glabella_ahead_porion\":{d:.1},\"opisth_behind_porion\":{d:.1},\"basion_over_menton\":{d:.1},\"porion_over_menton\":{d:.1}}}\n", .{ (g_front - d.eam_z) * mm, (op_back + d.eam_z) * mm, (d.occ_y - d.y_chin) * mm, (d.tmj_y - d.y_chin) * mm });
}

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const d = skullDimsFromSpec(sp);
    const sc = d.scale_f;
    const cr_ctx = makeCraniumCtx(d);
    const md_ctx = makeMandibleCtx(d);
    if (anchors) |anc| {
        const occ_lift = 0.020 * d.st * sc;
        const inion_l = Vec3.init(0, d.y_eye - 0.024 * sc + occ_lift, d.z_occ_back + 0.008 * sc);
        anc.inion = atlas.pt(.head, inion_l);
        anc.chin_menton = atlas.pt(.head, Vec3.init(0, d.y_chin + 0.009 * sc, d.chin_z));
        anc.hyoid = atlas.pt(.neck, Vec3.init(0, sp.y_chin - (0.010 - 0.003 * d.st) * d.k, sp.neck_rz * 0.54));
        for ([2]f32{ 1.0, -1.0 }) |side| {
            const si = ba.sideIdx(side);
            bs.applyAtlasAnchors(atlas, &.{ .{ .dst = &anc.mastoid[si], .bone = .head, .bind_pos = Vec3.init(side * d.mast_x * 0.94, d.mast_y - 0.002 * sc * (1.0 - d.st), d.mast_z + 0.004 * sc) }, .{ .dst = &anc.coronoid_mandible[si], .bone = .head, .bind_pos = Vec3.init(side * md_ctx.coronoid_tip.x, md_ctx.coronoid_tip.y, md_ctx.coronoid_tip.z) }, .{ .dst = &anc.gonial_angle[si], .bone = .head, .bind_pos = Vec3.init(side * d.gonial_x, d.gonial_y, d.gonial_z) }, .{ .dst = &anc.mandible_body_lat[si], .bone = .head, .bind_pos = Vec3.init(side * md_ctx.body_lat.x, md_ctx.body_lat.y, md_ctx.body_lat.z) } });
            for ([4]usize{ 0, 1, 2, 4 }, 0..) |idx, zi| anc.zygomatic_arch[si][zi] = atlas.pt(.head, Vec3.init(side * cr_ctx.zyg_pts[idx].x, cr_ctx.zyg_pts[idx].y, cr_ctx.zyg_pts[idx].z));
            const nuchal_lat = Vec3.init(d.mast_x * 0.96, @max(d.mast_y + 0.008 * sc, inion_l.y - 0.006 * sc), lerp(inion_l.z, d.mast_z, 0.82));
            for (0..5) |ni| {
                const t = @as(f32, @floatFromInt(ni)) / 4.0;
                anc.superior_nuchal_line[si][ni] = atlas.pt(.head, Vec3.init(side * lerp(0.003 * sc, nuchal_lat.x, t), lerp(inion_l.y, nuchal_lat.y, t) + 0.0025 * sc * @sin(t * std.math.pi), lerp(inion_l.z, nuchal_lat.z, t) - 0.0035 * sc * @sin(t * std.math.pi)));
            }
            for (0..5) |ti| anc.temporal_line[si][ti] = atlas.pt(.head, Vec3.init(side * cr_ctx.tl_pts[ti].x, cr_ctx.tl_pts[ti].y, cr_ctx.tl_pts[ti].z));
        }
    }
    {
        const cy = sp.headCenterY();
        const hw_p = d.cr_w * 0.96;
        const hh_p = d.hh * 0.90;
        const up = Vec3.init(0, 1, 0);
        try bs.addBoneProxies(scene, &.{ bs.proxy("b_cranium", .{ atlas.pt(.head, Vec3.init(0, cy - hh_p * 0.24, d.z_occ_back + d.hd * 0.46)), atlas.pt(.head, Vec3.init(0, cy + hh_p * 0.16, d.z_occ_back + d.hd * 0.55)), atlas.pt(.head, Vec3.init(0, cy + hh_p * 0.46, 0.0)), atlas.pt(.head, Vec3.init(0, cy + hh_p * 0.38, d.z_face * 0.46)), atlas.pt(.head, Vec3.init(0, d.y_eye + d.orb_h + 0.005 * sc, d.z_face * 0.82)) }, .{ hw_p * 0.66, hw_p * 0.94, hw_p * 0.98, hw_p * 0.88, hw_p * 0.72 }, .{ hh_p * 0.36, hh_p * 0.58, hh_p * 0.60, hh_p * 0.50, hh_p * 0.30 }, up), bs.proxy("b_mandible", .{ atlas.pt(.head, Vec3.init(-d.gonial_x, d.gonial_y, d.gonial_z)), atlas.pt(.head, Vec3.init(-d.arch_w_lo * 0.95, d.y_chin + 0.018 * sc, d.chin_z - 0.022 * sc)), atlas.pt(.head, Vec3.init(0, d.y_chin + 0.012 * sc, d.chin_z)), atlas.pt(.head, Vec3.init(d.arch_w_lo * 0.95, d.y_chin + 0.018 * sc, d.chin_z - 0.022 * sc)), atlas.pt(.head, Vec3.init(d.gonial_x, d.gonial_y, d.gonial_z)) }, .{ 0.010 * sc, 0.011 * sc, 0.012 * sc, 0.011 * sc, 0.010 * sc }, .{ 0.007 * sc, 0.008 * sc, 0.008 * sc, 0.008 * sc, 0.007 * sc }, up), bs.proxy("b_zygomatic_arch_l", .{ atlas.pt(.head, cr_ctx.zyg_pts[0]), atlas.pt(.head, cr_ctx.zyg_pts[2]), atlas.pt(.head, cr_ctx.zyg_pts[4]) }, .{ 0.008 * sc, 0.006 * sc, 0.005 * sc }, .{ 0.006 * sc, 0.005 * sc, 0.005 * sc }, up), bs.proxy("b_zygomatic_arch_r", .{ atlas.pt(.head, Vec3.init(-cr_ctx.zyg_pts[0].x, cr_ctx.zyg_pts[0].y, cr_ctx.zyg_pts[0].z)), atlas.pt(.head, Vec3.init(-cr_ctx.zyg_pts[2].x, cr_ctx.zyg_pts[2].y, cr_ctx.zyg_pts[2].z)), atlas.pt(.head, Vec3.init(-cr_ctx.zyg_pts[4].x, cr_ctx.zyg_pts[4].y, cr_ctx.zyg_pts[4].z)) }, .{ 0.008 * sc, 0.006 * sc, 0.005 * sc }, .{ 0.006 * sc, 0.005 * sc, 0.005 * sc }, up) });
    }
    const xf: bs.AtlasXform = .{ .atlas = atlas, .bone = .head };
    try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-@max(d.cr_w, d.zyg_w) - 0.012 * sc, @min(@min(d.occ_y, d.mast_y) - 0.014 * sc, d.y_mouth - 0.006 * sc), d.z_occ_back - 0.018 * sc), Vec3.init(@max(d.cr_w, d.zyg_w) + 0.012 * sc, d.y_crown + 0.004 * sc, d.z_face + 0.018 * sc), 80, 84, 82, &cr_ctx, evalCranium, xf, bs.AtlasXform.map, 2, false, .bone);
    try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-(@max(d.tmj_x, d.gonial_x) + 0.014 * sc), d.y_chin - 0.006 * sc, d.tmj_z - 0.015 * sc), Vec3.init(@max(d.tmj_x, d.gonial_x) + 0.014 * sc, d.tmj_y + 0.013 * sc, @max(d.chin_z, d.z_inc_lo) + 0.018 * sc), 58, 50, 56, &md_ctx, evalMandible, xf, bs.AtlasXform.map, 2, false, .bone);
    const pad_t = 0.006 * sc;
    try bs.extractSdfBatch(mesh.gpa, mesh, &[_]bs.SdfBoxSpec(DentalArchCtx, bs.AtlasXform){
        .{ .bmin = Vec3.init(-d.arch_w_up - pad_t, d.y_mouth - 0.006 * sc, d.z_inc_up - d.arch_len_up - 0.010 * sc), .bmax = Vec3.init(d.arch_w_up + pad_t, d.y_mouth + 0.016 * sc, d.z_inc_up + pad_t), .nx = 48, .ny = 20, .nz = 42, .ctx = makeDentalArchCtx(d, true), .xform_ctx = xf, .smooth_iters = 1 },
        .{ .bmin = Vec3.init(-d.arch_w_lo - pad_t, d.y_mouth - 0.016 * sc, d.z_inc_lo - d.arch_len_lo - 0.010 * sc), .bmax = Vec3.init(d.arch_w_lo + pad_t, d.y_mouth + 0.006 * sc, d.z_inc_lo + pad_t), .nx = 46, .ny = 20, .nz = 40, .ctx = makeDentalArchCtx(d, false), .xform_ctx = xf, .smooth_iters = 1 },
    }, evalDentalArch, bs.AtlasXform.map);
}
