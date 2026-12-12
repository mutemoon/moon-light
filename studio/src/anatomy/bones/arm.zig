const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const bs = @import("sculpt.zig");
const anchors_mod = @import("../anchors.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;
const LandmarkAtlas = ansur.LandmarkAtlas;
const QuadMesh = qm.QuadMesh;
const AnatomyScene = sys.AnatomyScene;
const lerpV = bs.lerpV;

const SdfCtx = struct {
    ops: bs.OpBuf(60) = .{},
    fn eval(self: *const SdfCtx, p: Vec3) f32 {
        return bs.evalSdfOps(self.ops.slice(), 1e6, p);
    }
};

const ClavicleCtx = struct { len: f32, k: f32, br: f32, sex: f32, stylize_anime: f32, s_amp_med: f32, s_amp_lat: f32, ops: bs.OpBuf(8) };

fn clavCenterAt(self: ClavicleCtx, t: f32) Vec3 {
    const tc = bs.clamp01(t);
    const s1 = @sin(tc * std.math.pi);
    const z = (self.s_amp_med * s1 * (1.0 - 0.54 * tc) - self.s_amp_lat * std.math.pow(f32, tc, 2.55) * (1.0 - tc) * 7.8) * (0.88 + 0.22 * self.sex);
    return Vec3.init(tc * self.len, 0.0042 * self.k * s1 * (0.58 + 0.42 * tc) * (1.0 - 0.35 * self.stylize_anime), z);
}

fn clavTangentAt(self: ClavicleCtx, t: f32) Vec3 {
    const d = clavCenterAt(self, @min(1.0, t + 0.004)).sub(clavCenterAt(self, @max(0.0, t - 0.004)));
    return if (d.dot(d) > 1e-10) d.norm() else Vec3.init(1, 0, 0);
}

fn makeClavicleCtx(len: f32, k: f32, br: f32, sex: f32, stylize_anime: f32, clav_c: f32) ClavicleCtx {
    var ctx: ClavicleCtx = .{ .len = len, .k = k, .br = br, .sex = sex, .stylize_anime = stylize_anime, .s_amp_med = (0.023 - 0.011 * stylize_anime) * k * clav_c, .s_amp_lat = (0.016 - 0.007 * stylize_anime) * k * clav_c, .ops = .{} };
    const sex_r = 0.90 + 0.18 * sex;
    ctx.ops.ell(.smin, 0.0038 * br, clavCenterAt(ctx, 0.010).add(Vec3.init(-0.0020 * br, 0.0014 * br, 0.0005 * br)), Vec3.init(0.0102, 0.0118, 0.0108).mul(br * sex_r));
    ctx.ops.plane(.smax, 0.0018 * br, Vec3.init(-0.0054 * br, 0, 0), Vec3.init(-0.92, -0.36, 0.14));
    ctx.ops.ell(.smin, 0.0032 * br, clavCenterAt(ctx, 0.975).add(Vec3.init(0.0010 * br, -0.0007 * br, -0.0004 * br)), Vec3.init(0.0110, 0.0042 * sex_r, 0.0110 * sex_r).mul(br));
    ctx.ops.plane(.smax, 0.0016 * br, Vec3.init(len + 0.0026 * br, 0, 0), Vec3.init(0.94, 0.08, -0.32));
    ctx.ops.ell(.smin, 0.0030 * br, clavCenterAt(ctx, 0.75).add(Vec3.init(0, -0.0046 * br, -0.0062 * br)), Vec3.init(0.0068, 0.0042, 0.0052).mul(br * (0.78 + 0.34 * sex)));
    ctx.ops.cap(.sub, 0.0024 * br, clavCenterAt(ctx, 0.28).add(Vec3.init(0, -0.0074 * br * sex_r, 0)), clavCenterAt(ctx, 0.60).add(Vec3.init(0, -0.0070 * br * sex_r, 0)), 0.0028 * br);
    return ctx;
}

fn evalClavicle(self: *const ClavicleCtx, p: Vec3) f32 {
    const br = self.br;
    const sex_r = 0.90 + 0.18 * self.sex;
    var t = bs.clamp01(p.x / @max(self.len, 0.05));
    for (0..3) |_| t = bs.clamp01(t + p.sub(clavCenterAt(self.*, t)).dot(clavTangentAt(self.*, t)) / @max(self.len, 0.05));
    const c = clavCenterAt(self.*, t);
    const tan = clavTangentAt(self.*, t);
    const up = Vec3.init(0, 1, 0).sub(tan.mul(tan.y)).norm();
    const ant = up.cross(tan).norm();
    const rel = p.sub(c);
    const st_w = std.math.pow(f32, @max(0.0, 1.0 - t / 0.25), 2.0);
    const lat_w = bs.smoothstep(0.54, 0.96, t);
    const ry = (0.0056 + 0.0056 * st_w - 0.0014 * lat_w) * br * sex_r;
    const rz = (0.0063 + 0.0046 * st_w + 0.0056 * lat_w) * br * sex_r;
    const d0 = bs.sdEllipsoid(Vec3.init(rel.dot(tan), rel.dot(up), rel.dot(ant)), Vec3{}, Vec3.init(@min(ry, rz), ry, rz));
    return bs.evalSdfOps(self.ops.slice(), d0, p);
}

const ScapulaCtx = struct { v_sup_med: Vec3, v_spine_med: Vec3, v_inf: Vec3, v_neck: Vec3, p_glenoid: Vec3, p_acro_root: Vec3, p_acro_mid: Vec3, p_acro_tip: Vec3, k: f32, br: f32, curve_x: f32, curve_y: f32, sheet_ops: bs.OpBuf(4), blade_ops: bs.OpBuf(20), body_ops: bs.OpBuf(40), bb_pts: [20]Vec3 };

fn scapulaSurfZ(self: ScapulaCtx, x: f32, y: f32) f32 {
    const dx = (x - (0.50 * (self.v_inf.x + self.v_spine_med.x) + 0.020 * self.k)) / (0.036 * self.k);
    const dy = (y - (0.55 * self.v_inf.y + 0.45 * self.v_spine_med.y)) / (0.048 * self.k);
    const sdx = (x - (0.48 * self.v_sup_med.x + 0.52 * self.v_neck.x)) / (0.032 * self.k);
    const sdy = (y - (0.50 * self.v_sup_med.y + 0.50 * self.v_spine_med.y + 0.004 * self.k)) / (0.016 * self.k);
    return (0.0135 * self.k - self.curve_x * x * x - self.curve_y * y * y) - 0.0040 * self.br * @exp(-0.5 * (dx * dx + dy * dy)) - 0.0030 * self.br * @exp(-0.5 * (sdx * sdx + sdy * sdy));
}

fn makeScapulaCtx(v_sup_med: Vec3, v_spine_med: Vec3, v_inf: Vec3, v_neck: Vec3, p_glenoid: Vec3, p_acro_root: Vec3, p_acro_mid: Vec3, p_acro_tip: Vec3, p_cor_base: Vec3, p_cor_knee: Vec3, p_cor_tip: Vec3, glen_dir: Vec3, k: f32, br: f32, sex: f32) ScapulaCtx {
    var c: ScapulaCtx = .{ .v_sup_med = v_sup_med, .v_spine_med = v_spine_med, .v_inf = v_inf, .v_neck = v_neck, .p_glenoid = p_glenoid, .p_acro_root = p_acro_root, .p_acro_mid = p_acro_mid, .p_acro_tip = p_acro_tip, .k = k, .br = br, .curve_x = 2.15 / @max(k, 0.6), .curve_y = 0.88 / @max(k, 0.6), .sheet_ops = .{}, .blade_ops = .{}, .body_ops = .{}, .bb_pts = undefined };
    const sex_edge = 0.88 + 0.22 * sex;
    const v_sup_soft = v_sup_med.add(Vec3.init(0.003 * k, -0.004 * k, 0.0));
    const v_inf_soft = v_inf.add(Vec3.init(0.003 * k, 0.006 * k, 0.0));
    const v_med_bow = lerpV(v_inf_soft, v_spine_med, 0.50).add(Vec3.init(-0.0078 * k, 0.0, 0.0));
    const v_lat_mid = lerpV(v_inf_soft, v_neck, 0.46).add(Vec3.init(0.0008 * k, 0.0, 0.0));
    for ([4][3]Vec3{ .{ v_sup_soft, v_spine_med, v_neck }, .{ v_spine_med, v_med_bow, v_neck }, .{ v_med_bow, v_inf_soft, v_lat_mid }, .{ v_med_bow, v_lat_mid, v_neck } }, 0..) |tv, ti| c.sheet_ops.tri(if (ti == 0) .set else .min, 0, tv[0], tv[1], tv[2], 0);
    c.blade_ops.ellBatch(.smin, &.{ 0.0120 * br, 0.0090 * br }, &.{ v_inf_soft.add(Vec3.init(0.0042 * k, 0.0090 * k, 0.0005 * br)), v_sup_soft.add(Vec3.init(0.0082 * k, -0.0040 * k, 0.0)) }, &.{ Vec3.init(0.0155 * k, 0.0145 * k, 0.0056 * br * sex_edge), Vec3.init(0.0135 * k, 0.0102 * k, 0.0048 * br * sex_edge) });
    const ax_m = v_lat_mid.add(Vec3.init(0.0035 * br, 0.0, 0.0010 * br));
    c.blade_ops.coneGroup(.smin, 0.0070 * br, 0.0060 * br, &.{ v_inf_soft.add(Vec3.init(0.0065 * br, 0.006 * k, 0.0010 * br)), ax_m, v_neck.add(Vec3.init(-0.001 * br, -0.015 * k, -0.0008 * br)) }, &.{ 0.0064 * br * sex_edge, 0.0072 * br * sex_edge, 0.0092 * br * sex_edge });
    c.blade_ops.coneGroup(.smin, 0.0065 * br, 0.0055 * br, &.{ v_inf_soft.add(Vec3.init(-0.001 * k, 0.004 * k, 0.0004 * br)), v_med_bow, v_spine_med, v_sup_soft.add(Vec3.init(0.003 * k, -0.002 * k, 0.0004 * br)) }, &.{ 0.0056 * br * sex_edge, 0.0050 * br * sex_edge, 0.0052 * br * sex_edge, 0.0046 * br * sex_edge });
    c.blade_ops.cone(.smin, 0.0050 * br, v_sup_soft.add(Vec3.init(0.005 * k, -0.001 * k, 0)), lerpV(v_sup_soft, v_neck, 0.48).add(Vec3.init(0.0, 0.0015 * k, 0.0)), 0.0044 * br, 0.0038 * br);
    const notch_c = lerpV(v_sup_soft, v_neck, 0.68).add(Vec3.init(0.0, 0.0038 * k, 0.0));
    c.blade_ops.cap(.sub, 0.0020 * br, notch_c.add(Vec3.init(0, 0, -0.028 * k)), notch_c.add(Vec3.init(0, 0, 0.028 * k)), 0.0068 * br);
    c.blade_ops.ellBatch(.sub, &.{ 0.0064 * br, 0.0046 * br }, &.{ Vec3.init(0.50 * (v_inf_soft.x + v_spine_med.x) + 0.020 * k, 0.55 * v_inf_soft.y + 0.45 * v_spine_med.y, 0.0152 * br), Vec3.init(0.46 * v_sup_soft.x + 0.54 * v_neck.x, 0.52 * v_sup_soft.y + 0.48 * v_spine_med.y + 0.003 * k, 0.0142 * br) }, &.{ Vec3.init(0.029 * k, 0.040 * k, 0.0128 * br), Vec3.init(0.026 * k, 0.014 * k, 0.0114 * br) });
    const sp_z0 = scapulaSurfZ(c, v_spine_med.x + 0.005 * k, v_spine_med.y);
    const sp0 = Vec3.init(v_spine_med.x + 0.005 * k, v_spine_med.y, sp_z0 + 0.0020 * br);
    const sp_root_hi = Vec3.init(v_spine_med.x + 0.002 * k, v_spine_med.y + 0.013 * k, sp_z0 + 0.0012 * br);
    const sp_root_lo = Vec3.init(v_spine_med.x + 0.002 * k, v_spine_med.y - 0.014 * k, sp_z0 + 0.0012 * br);
    const sp1 = lerpV(sp0, p_acro_root, 0.54).add(Vec3.init(0.0, 0.0028 * k, 0.0138 * (0.94 + 0.22 * sex) * br));
    const sp_b_mid = Vec3.init(sp1.x, sp1.y - 0.003 * k, scapulaSurfZ(c, sp1.x, sp1.y - 0.003 * k));
    const sp_b_lat = Vec3.init(v_neck.x - 0.009 * k, v_neck.y + 0.007 * k, scapulaSurfZ(c, v_neck.x - 0.009 * k, v_neck.y + 0.007 * k));
    const delt_c = lerpV(sp0, sp1, 0.58).add(Vec3.init(0.0, -0.0054 * br, 0.0026 * br));
    const bo = &c.body_ops;
    bo.push();
    bo.tri(.set, 0, sp_root_hi, sp_root_lo, lerpV(sp0, sp1, 0.36), 0.0040 * br);
    bo.push();
    bo.tri(.set, 0, sp0, sp1, sp_b_mid, 0.0052 * br);
    bo.push();
    bo.tri(.set, 0, sp1, p_acro_root, sp_b_lat, 0.0056 * br);
    bo.tri(.smin, 0.0042 * br, sp_b_mid, sp_b_lat, sp1, 0.0052 * br);
    bo.pop(.smin, 0.0042 * br);
    bo.pop(.smin, 0.0056 * br);
    bo.fcapGroup(.smin, 0.0052 * br, 0.0050 * br, &.{ sp0, sp1, p_acro_root }, Vec3.init(0, 1, 0.14), &.{ 0.0050 * br * sex_edge, 0.0096 * br * sex_edge, 0.0124 * br * sex_edge }, &.{ 0.0042 * br, 0.0066 * br, 0.0062 * br });
    bo.ell(.smin, 0.0040 * br, delt_c, Vec3.init(0.0140, 0.0068, 0.0060).mul(br * sex_edge));
    bo.push();
    bo.fcap(.set, 0, p_acro_root, p_acro_mid, Vec3.init(0, 1, 0.05), 0.0114 * br * sex_edge, 0.0126 * br * sex_edge, 0.0054 * br, 0.0047 * br);
    bo.fcap(.smin, 0.0050 * br, p_acro_mid, p_acro_tip, Vec3.init(0, 1, 0.03), 0.0126 * br * sex_edge, 0.0112 * br * sex_edge, 0.0047 * br, 0.0044 * br);
    bo.ellBatch(.smin, &.{ 0.0048 * br, 0.0042 * br }, &.{ lerpV(p_acro_mid, p_acro_tip, 0.46).add(Vec3.init(0.0, -0.0004 * br, -0.0008 * br)), p_acro_root.add(Vec3.init(0.0035 * br, -0.0006 * k, 0.0020 * br)) }, &.{ Vec3.init(0.0124 * sex_edge, 0.0045 * sex_edge, 0.0144 * sex_edge).mul(br), Vec3.init(0.0102, 0.0056, 0.0092).mul(br * sex_edge) });
    bo.plane(.smax, 0.0020 * br, p_acro_tip.add(Vec3.init(-0.0088 * br, 0.0, -0.0042 * br)), Vec3.init(-0.88, 0.05, -0.46));
    bo.pop(.smin, 0.0054 * br);
    bo.pop(.smin, 0.0052 * br);
    const sgn_a = p_glenoid.add(Vec3.init(-0.0125 * br, 0.001 * br, 0.0085 * br));
    bo.cap(.sub, 0.0022 * br, sgn_a, sgn_a.add(Vec3.init(0.0, 0.0135 * br, 0.004 * br)), 0.0048 * br);
    const neck_c = Vec3.init(v_neck.x, v_neck.y, scapulaSurfZ(c, v_neck.x, v_neck.y));
    const gf = bs.makeFrame(glen_dir, Vec3.init(0, 1, 0));
    bo.push();
    bo.cone(.set, 0, neck_c, p_glenoid.sub(glen_dir.mul(0.005 * br)), 0.0114 * br, 0.0136 * br);
    bo.push();
    bo.ellF(.set, 0, p_glenoid.add(Vec3.init(0, -0.0038 * br, 0)), gf.ux, gf.uy, gf.uz, Vec3.init(0.0144, 0.0100, 0.0166).mul(br));
    bo.ellF(.smin, 0.005 * br, p_glenoid.add(Vec3.init(0, 0.0070 * br, 0)), gf.ux, gf.uy, gf.uz, Vec3.init(0.0110, 0.0090, 0.0126).mul(br));
    bo.pop(.smin, 0.0046 * br);
    bo.push();
    bo.sph(.set, 0, p_glenoid.add(Vec3.init(-0.002 * br, 0.0185 * br, 0)), 0.0052 * br * sex_edge);
    bo.sph(.smin, 0.002 * br, p_glenoid.add(Vec3.init(-0.0035 * br, -0.0198 * br, 0.001 * br)), 0.0064 * br * sex_edge);
    bo.pop(.smin, 0.0036 * br);
    bo.ellF(.sub, 0.0026 * br, p_glenoid.add(glen_dir.mul(0.0134 * br)), gf.ux, gf.uy, gf.uz, Vec3.init(0.0128, 0.0114, 0.0176).mul(br));
    bo.pop(.smin, 0.0046 * br);
    bo.push();
    bo.cone(.set, 0, p_cor_base, p_cor_knee, 0.0086 * br * sex_edge, 0.0076 * br * sex_edge);
    bo.fcap(.smin, 0.0036 * br, p_cor_knee, p_cor_tip, Vec3.init(0, 1, 0.2), 0.0078 * br * sex_edge, 0.0065 * br * sex_edge, 0.0060 * br * sex_edge, 0.0050 * br * sex_edge);
    bo.ell(.smin, 0.0026 * br, p_cor_tip, Vec3.init(0.0076, 0.0054, 0.0074).mul(br * sex_edge));
    bo.pop(.smin, 0.0042 * br);
    c.bb_pts = .{ Vec3.init(v_sup_med.x, v_sup_med.y, scapulaSurfZ(c, v_sup_med.x, v_sup_med.y)), Vec3.init(v_spine_med.x, v_spine_med.y, scapulaSurfZ(c, v_spine_med.x, v_spine_med.y)), Vec3.init(v_inf.x, v_inf.y, scapulaSurfZ(c, v_inf.x, v_inf.y)), neck_c, Vec3.init(0.0, 0.0, scapulaSurfZ(c, 0.0, 0.0)), sp0, sp_root_hi, sp_root_lo, sp1, p_acro_root, sp_b_mid, sp_b_lat, delt_c, p_glenoid, p_acro_root, p_acro_mid, p_acro_tip, p_cor_base, p_cor_knee, p_cor_tip };
    return c;
}

fn evalScapula(self: *const ScapulaCtx, p: Vec3) f32 {
    const pb = Vec3.init(p.x, p.y, p.z - scapulaSurfZ(self.*, p.x, p.y));
    const blade = bs.evalSdfOps(self.blade_ops.slice(), bs.evalSdfOps(self.sheet_ops.slice(), 1e6, pb) - 0.0038 * self.br, pb);
    return bs.evalSdfOps(self.body_ops.slice(), blade, p);
}

fn makeHumerusCtx(L: f32, k: f32, br: f32, sex: f32, rw: f32) SdfCtx {
    const sex_m = 0.90 + 0.22 * sex;
    const c_head = Vec3.init(-0.0094 * br, -0.0015 * k, -0.0028 * br);
    const gt_a = Vec3.init(0.0128 * br, 0.0012 * k, -0.0034 * br);
    const gt_b = Vec3.init(0.0090 * br, 0.0210 * k, -0.0010 * br);
    const lt_a = Vec3.init(-0.0046 * br, 0.0082 * k, 0.0134 * br);
    const s0 = Vec3.init(0.0010 * br, 0.019 * k, 0.0);
    const s1 = Vec3.init(0.0014 * br, L * 0.38, -0.0014 * br);
    const s2 = Vec3.init(0.0002 * br, L * 0.72, -0.0018 * br);
    const s3 = Vec3.init(-0.0010 * br, L - 0.007 * k, 0.0004 * br);
    const dt_m = Vec3.init(0.0064 * br * rw, L * 0.40, 0.0018 * br);
    const med_s_mid = Vec3.init(-0.0118 * br, L * 0.84, -0.0018 * br);
    const lat_s_mid = Vec3.init(0.0118 * br, L * 0.82, -0.0010 * br);
    const troch_y = L + 0.0024 * k;
    const troch_z = 0.0038 * br;

    var c: SdfCtx = .{};
    const b = &c.ops;
    b.ell(.set, 0, c_head, Vec3.init(0.0202, 0.0198, 0.0192).mul(br * (0.98 + 0.04 * rw)));
    b.cone(.smin, 0.0044 * br, c_head.add(Vec3.init(0.006 * br, 0.005 * k, 0.0)), Vec3.init(0.0010 * br, 0.022 * k, 0.0), 0.0156 * br * rw, 0.0114 * br * rw);
    const neck_ax = Vec3.init(-0.72, -0.62, -0.31).norm();
    b.torus(.sub, 0.0024 * br, c_head.add(neck_ax.mul(-0.0050 * br)), neck_ax, 0.0202 * br, 0.0034 * br);
    b.push();
    b.ell(.set, 0, gt_a, Vec3.init(0.0114, 0.0124, 0.0120).mul(br * rw));
    b.cone(.smin, 0.0042 * br, gt_a, gt_b, 0.0104 * br * rw, 0.0086 * br * rw);
    b.cone(.smin, 0.0052 * br, gt_b, Vec3.init(0.0068 * br, 0.058 * k, 0.0048 * br), 0.0072 * br * rw, 0.0046 * br * rw);
    b.pop(.smin, 0.0036 * br);
    b.push();
    b.ell(.set, 0, lt_a, Vec3.init(0.0084, 0.0098, 0.0090).mul(br * rw));
    b.cone(.smin, 0.0046 * br, lt_a, Vec3.init(-0.0028 * br, 0.048 * k, 0.0076 * br), 0.0064 * br * rw, 0.0040 * br * rw);
    b.pop(.smin, 0.0032 * br);
    b.cone(.sub, 0.0020 * br, Vec3.init(0.0038 * br, -0.004 * k, 0.0134 * br), Vec3.init(0.0014 * br, 0.058 * k, 0.0104 * br), 0.0058 * br, 0.0038 * br);
    b.push();
    b.cone(.set, 0, s0, s1, 0.0116 * br * rw, 0.0102 * br * rw);
    b.push();
    b.cone(.set, 0, s1, s2, 0.0102 * br * rw, 0.0095 * br * rw);
    b.fcap(.smin, 0.0064 * br, s2, s3, Vec3.init(0, 0, 1), 0.0096 * br * rw, 0.0160 * br, 0.0088 * br * rw, 0.0078 * br);
    b.pop(.smin, 0.0064 * br);
    b.fcapGroup(.smin, 0.0068 * br, 0.0050 * br, &.{ Vec3.init(0.0056 * br * rw, L * 0.28, 0.0014 * br), dt_m, Vec3.init(0.0042 * br * rw, L * 0.50, 0.0016 * br) }, Vec3.init(0, 0, 1), &.{ 0.0050 * br * sex_m * rw, 0.0058 * br * sex_m * rw, 0.0038 * br }, &.{ 0.0050 * br, 0.0052 * br, 0.0038 * br });
    b.cap(.sub, 0.0042 * br, Vec3.init(-0.003 * br, L * 0.38, -0.0120 * br * rw), Vec3.init(0.009 * br, L * 0.56, -0.0090 * br * rw), 0.0032 * br);
    b.push();
    b.fcap(.set, 0, Vec3.init(-0.0062 * br, L * 0.72, -0.0012 * br), med_s_mid, Vec3.init(0, 0, 1), 0.0038 * br, 0.0046 * br, 0.0040 * br, 0.0046 * br);
    b.fcap(.smin, 0.0042 * br, med_s_mid, Vec3.init(-0.0272 * br, L - 0.0062 * k, -0.0032 * br), Vec3.init(0, 0, 1), 0.0046 * br, 0.0062 * br * sex_m, 0.0046 * br, 0.0052 * br);
    b.fcapGroup(.smin, 0.003 * br, 0.0042 * br, &.{ Vec3.init(0.0064 * br, L * 0.69, -0.0010 * br), lat_s_mid, Vec3.init(0.0218 * br, L - 0.0072 * k, -0.0012 * br) }, Vec3.init(0, 0, 1), &.{ 0.0040 * br, 0.0050 * br, 0.0056 * br * sex_m }, &.{ 0.0038 * br, 0.0044 * br, 0.0048 * br });
    b.pop(.smin, 0.0045 * br);
    b.pop(.smin, 0.0055 * br);
    b.push();
    b.fcap(.set, 0, Vec3.init(-0.023 * br, L - 0.0055 * k, 0.0004 * br), Vec3.init(0.0195 * br, L - 0.0055 * k, 0.0010 * br), Vec3.init(0, 0, 1), 0.0080 * br, 0.0076 * br, 0.0076 * br, 0.0072 * br);
    b.push();
    b.cone(.set, 0, Vec3.init(-0.0175 * br, L - 0.0058 * k, -0.0015 * br), Vec3.init(-0.0308 * br * (0.94 + 0.09 * sex), L - 0.0062 * k, -0.0040 * br), 0.0074 * br, 0.0060 * br * sex_m);
    b.ell(.smin, 0.0032 * br, Vec3.init(-0.0302 * br * (0.94 + 0.09 * sex), L - 0.0064 * k, -0.0038 * br), Vec3.init(0.0078, 0.0072, 0.0068).mul(br * sex_m));
    b.ell(.smin, 0.0034 * br, Vec3.init(0.0226 * br, L - 0.0072 * k, -0.0008 * br), Vec3.init(0.0068, 0.0068, 0.0066).mul(br * sex_m));
    b.pop(.smin, 0.0040 * br);
    b.push();
    b.cap(.set, 0, Vec3.init(-0.0124 * br, troch_y + 0.0015 * k, troch_z), Vec3.init(-0.0002 * br, troch_y + 0.0002 * k, troch_z), 0.0068 * br);
    b.push();
    b.ell(.set, 0, Vec3.init(-0.0124 * br, troch_y + 0.0026 * k, troch_z), Vec3.init(0.0046, 0.0102, 0.0104).mul(br));
    b.ell(.smin, 0.0022 * br, Vec3.init(-0.0002 * br, troch_y + 0.0004 * k, troch_z), Vec3.init(0.0042, 0.0088, 0.0090).mul(br));
    b.pop(.smin, 0.0024 * br);
    b.torus(.sub, 0.0013 * br, Vec3.init(-0.0064 * br, troch_y + 0.0011 * k, troch_z), Vec3.init(1.0, -0.14, 0.08), 0.0104 * br, 0.0043 * br);
    b.ell(.smin, 0.0018 * br, Vec3.init(0.0116 * br, L + 0.0012 * k, 0.0056 * br), Vec3.init(0.0084, 0.0086, 0.0094).mul(br));
    b.pop(.smin, 0.0030 * br);
    b.torus(.sub, 0.0012 * br, Vec3.init(0.0038 * br, L + 0.0012 * k, 0.0050 * br), Vec3.init(1, 0, 0), 0.0106 * br, 0.0031 * br);
    b.cap(.sub, 0.0018 * br, Vec3.init(-0.0225 * br, L - 0.015 * k, -0.0105 * br), Vec3.init(-0.0245 * br, L + 0.002 * k, -0.0095 * br), 0.0034 * br);
    b.pop(.smin, 0.0038 * br);
    b.ellBatch(.sub, &.{ 0.0014 * br, 0.0013 * br, 0.0013 * br }, &.{ Vec3.init(-0.0034 * br, L - 0.0144 * k, -0.0110 * br), Vec3.init(-0.0050 * br, L - 0.0124 * k, 0.0116 * br), Vec3.init(0.0110 * br, L - 0.0122 * k, 0.0116 * br) }, &.{ Vec3.init(0.0096, 0.0096, 0.0094).mul(br), Vec3.init(0.0072, 0.0068, 0.0068).mul(br), Vec3.init(0.0062, 0.0060, 0.0064).mul(br) });
    return c;
}

fn makeUlnaCtx(L: f32, k: f32, br: f32, sex: f32, rw: f32) SdfCtx {
    const sex_m = 0.90 + 0.18 * sex;
    const ol_top = Vec3.init(0.0, -0.0168 * k, -0.0118 * br);
    const ol_beak = Vec3.init(0.0, -0.0138 * k, -0.0086 * br);
    const s0 = Vec3.init(0.0, 0.022 * k, -0.0025 * br);
    const s1 = Vec3.init(-0.0030 * br, L * 0.36, -0.0048 * br);
    const s2 = Vec3.init(-0.0018 * br, L * 0.72, -0.0028 * br);
    const s3 = Vec3.init(0.0, L - 0.013 * k, 0.0);
    var c: SdfCtx = .{};
    const b = &c.ops;
    b.fcap(.set, 0, ol_top, Vec3.init(0.0, 0.0145 * k, -0.0076 * br), Vec3.init(1, 0, 0), 0.0086 * br * sex_m, 0.0094 * br, 0.0088 * br, 0.0080 * br);
    b.push();
    b.ell(.set, 0, lerpV(ol_top, ol_beak, 0.55), Vec3.init(0.0080, 0.0056, 0.0054).mul(br));
    b.sph(.smin, 0.0024 * br, ol_beak, 0.0032 * br);
    b.pop(.smin, 0.0028 * br);
    b.push();
    b.fcap(.set, 0, Vec3.init(0.0, 0.0132 * k, -0.0018 * br), Vec3.init(0.0, 0.0114 * k, 0.0122 * br), Vec3.init(0, 1, 0), 0.0088 * br, 0.0058 * br, 0.0056 * br, 0.0038 * br);
    b.ell(.smin, 0.0028 * br, Vec3.init(-0.0005 * br, 0.0235 * k, 0.0054 * br), Vec3.init(0.0058, 0.0086, 0.0056).mul(br * sex_m * rw));
    b.pop(.smin, 0.0034 * br);
    b.cap(.sub, 0.0018 * br, Vec3.init(-0.018 * br, -0.0004 * k, 0.0048 * br), Vec3.init(0.018 * br, -0.0004 * k, 0.0048 * br), 0.0106 * br);
    b.push();
    b.torus(.set, 0, Vec3.init(0.0, -0.0004 * k, 0.0048 * br), Vec3.init(1, 0, 0), 0.0108 * br, 0.0018 * br);
    b.plane(.max, 0, Vec3.init(0, 0, 0.0025 * br), Vec3.init(0, 0, 1));
    b.pop(.smin, 0.0020 * br);
    b.ell(.sub, 0.0018 * br, Vec3.init(0.0114 * br, 0.0124 * k, 0.0046 * br), Vec3.init(0.0064, 0.0066, 0.0074).mul(br));
    b.push();
    b.cone(.set, 0, s0, s1, 0.0084 * br * rw, 0.0069 * br * rw);
    b.coneGroup(.smin, 0.005 * br, 0.005 * br, &.{ s1, s2, s3 }, &.{ 0.0069 * br * rw, 0.0056 * br * rw, 0.0046 * br * rw });
    b.fcap(.smin, 0.0035 * br, Vec3.init(0.0038 * br, L * 0.18, 0.0016 * br), Vec3.init(0.0020 * br, L * 0.76, 0.0016 * br), Vec3.init(0, 0, 1), 0.0038 * br * rw, 0.0026 * br * rw, 0.0024 * br, 0.0019 * br);
    b.pop(.smin, 0.0042 * br);
    b.push();
    b.ell(.set, 0, Vec3.init(0.0, L - 0.0032 * k, 0.0), Vec3.init(0.0068, 0.0064, 0.0072).mul(br));
    b.plane(.smax, 0.0016 * br, Vec3.init(0, L + 0.0022 * k, 0), Vec3.init(0, 1, 0));
    b.cone(.smin, 0.0016 * br, Vec3.init(0.0024 * br, L - 0.0020 * k, -0.0042 * br), Vec3.init(0.0032 * br, L + 0.0082 * k, -0.0068 * br), 0.0030 * br, 0.0017 * br);
    b.sph(.sub, 0.0011 * br, Vec3.init(0.0016 * br, L + 0.0048 * k, -0.0014 * br), 0.0029 * br);
    b.pop(.smin, 0.0032 * br);
    return c;
}

fn makeRadiusCtx(L: f32, k: f32, br: f32, sex: f32, rw: f32) SdfCtx {
    const sex_m = 0.90 + 0.18 * sex;
    const s0 = Vec3.init(0.0, 0.025 * k, 0.0);
    const s1 = Vec3.init(0.0056 * br, L * 0.36, 0.0034 * br);
    const s2 = Vec3.init(0.0064 * br, L * 0.65, 0.0040 * br);
    const s3 = Vec3.init(0.0008 * br, L - 0.017 * k, 0.0012 * br);
    var c: SdfCtx = .{};
    const b = &c.ops;
    b.ell(.set, 0, Vec3.init(0.0, 0.0046 * k, 0.0), Vec3.init(0.0098, 0.0049, 0.0098).mul(br));
    b.torus(.smin, 0.0016 * br, Vec3.init(0.0, 0.0046 * k, 0.0), Vec3.init(0, 1, 0), 0.0070 * br, 0.0030 * br);
    b.ell(.sub, 0.0014 * br, Vec3.init(0.0, -0.0022 * k, 0.0), Vec3.init(0.0074, 0.0052, 0.0074).mul(br));
    b.cone(.smin, 0.0020 * br, Vec3.init(0.0, 0.0080 * k, 0.0), s0, 0.0054 * br * rw, 0.0057 * br * rw);
    b.ell(.smin, 0.0042 * br, Vec3.init(-0.0044 * br, 0.0275 * k, 0.0032 * br), Vec3.init(0.0052, 0.0096, 0.0056).mul(br * sex_m * rw));
    b.push();
    b.cone(.set, 0, s0, s1, 0.0060 * br * rw, 0.0063 * br * rw);
    b.push();
    b.cone(.set, 0, s1, s2, 0.0063 * br * rw, 0.0070 * br * rw);
    b.fcap(.smin, 0.006 * br, s2, s3, Vec3.init(1, 0, 0), 0.0071 * br * rw, 0.0122 * br * rw, 0.0064 * br * rw, 0.0079 * br * rw);
    b.pop(.smin, 0.006 * br);
    b.fcap(.smin, 0.0035 * br, Vec3.init(0.0010 * br, L * 0.25, -0.0012 * br), Vec3.init(0.0014 * br, L * 0.78, -0.0016 * br), Vec3.init(1, 0, 0), 0.0035 * br * rw, 0.0040 * br * rw, 0.0025 * br, 0.0030 * br);
    b.pop(.smin, 0.004 * br);
    b.push();
    b.ell(.set, 0, Vec3.init(0.0, L - 0.006 * k, 0.0010 * br), Vec3.init(0.0084, 0.0120, 0.0146).mul(br));
    b.cone(.smin, 0.0026 * br, Vec3.init(0.0004 * br, L - 0.012 * k, 0.0098 * br), Vec3.init(0.0010 * br, L + 0.0108 * k, 0.0154 * br), 0.0058 * br, 0.0021 * br);
    b.ell(.smin, 0.0020 * br, Vec3.init(0.0086 * br, L - 0.0082 * k, 0.0024 * br), Vec3.init(0.0038, 0.0078, 0.0032).mul(br * sex_m));
    b.cap(.sub, 0.0018 * br, Vec3.init(0.0096 * br, L - 0.017 * k, -0.0028 * br), Vec3.init(0.0093 * br, L + 0.001 * k, -0.0024 * br), 0.0024 * br);
    b.cap(.sub, 0.0018 * br, Vec3.init(0.0094 * br, L - 0.016 * k, 0.0076 * br), Vec3.init(0.0090 * br, L + 0.002 * k, 0.0080 * br), 0.0022 * br);
    b.push();
    b.ell(.set, 0, Vec3.init(-0.0010 * br, L + 0.0082 * k, 0.0056 * br), Vec3.init(0.0072, 0.0076, 0.0080).mul(br));
    b.ell(.smin, 0.0020 * br, Vec3.init(-0.0012 * br, L + 0.0068 * k, -0.0052 * br), Vec3.init(0.0072, 0.0074, 0.0074).mul(br));
    b.pop(.sub, 0.0018 * br);
    b.ell(.sub, 0.0016 * br, Vec3.init(0.0, L - 0.004 * k, -0.0154 * br), Vec3.init(0.0066, 0.0068, 0.0058).mul(br));
    b.pop(.smin, 0.004 * br);
    return c;
}

const CarpalKind = enum { scaphoid, lunate, triquetrum, pisiform, trapezium, trapezoid, capitate, hamate };

const CarpalCtx = struct {
    ops: bs.OpBuf(8) = .{},

    fn make(kind: CarpalKind, r: Vec3, s: f32) CarpalCtx {
        var c: CarpalCtx = .{};
        const b = &c.ops;
        switch (kind) {
            .scaphoid => {
                b.ell(.set, 0, Vec3.init(-0.0020 * s, 0.0010 * s, -0.0026 * s), Vec3.init(0.0038, 0.0039, 0.0040).mul(s));
                b.cone(.smin, 0.0016 * s, Vec3.init(-0.0018 * s, 0.0008 * s, -0.0020 * s), Vec3.init(0.0024 * s, -0.0012 * s, 0.0024 * s), 0.0035 * s, 0.0036 * s);
                b.ell(.smin, 0.0015 * s, Vec3.init(0.0028 * s, -0.0040 * s, 0.0022 * s), Vec3.init(0.0028, 0.0031, 0.0028).mul(s));
                b.sph(.sub, 0.0010 * s, Vec3.init(-0.0062 * s, 0.0002 * s, 0.0044 * s), 0.0044 * s);
            },
            .lunate => {
                b.ell(.set, 0, Vec3.init(0, 0.0002 * s, -0.0006 * s), Vec3.init(r.x * 0.96, r.y * 0.96, r.z * 0.98));
                b.box(.smin, 0.0014 * s, Vec3.init(0, 0.0003 * s, -0.0002 * s), r.mul(0.56), r.y * 0.34);
                b.sph(.sub, 0.0010 * s, Vec3.init(-0.0004 * s, 0.0, r.z * 1.18), r.z * 0.88);
            },
            .triquetrum => {
                b.cone(.set, 0, Vec3.init(0.0028 * s, 0.0004 * s, -0.0004 * s), Vec3.init(-0.0032 * s, -0.0004 * s, 0.0014 * s), 0.0043 * s, 0.0028 * s);
                b.box(.smin, 0.0014 * s, Vec3.init(0.0003 * s, 0.0005 * s, 0.0002 * s), Vec3.init(0.0031, 0.0028, 0.0030).mul(s), 0.0014 * s);
            },
            .pisiform => b.ell(.set, 0, Vec3{}, r.mul(0.92)),
            .trapezium => {
                b.box(.set, 0, Vec3{}, r.mul(0.58), r.y * 0.34);
                b.cone(.smin, 0.0014 * s, Vec3.init(0.0004 * s, -0.0020 * s, 0.0004 * s), Vec3.init(0.0010 * s, -0.0056 * s, 0.0012 * s), 0.0028 * s, 0.0020 * s);
                b.cap(.sub, 0.0010 * s, Vec3.init(0.0030 * s, -0.0044 * s, 0.0058 * s), Vec3.init(0.0036 * s, 0.0044 * s, 0.0058 * s), 0.0024 * s);
            },
            .trapezoid => {
                b.box(.set, 0, Vec3.init(0, 0.0005 * s, 0), r.mul(0.56), r.y * 0.34);
                b.cone(.smin, 0.0014 * s, Vec3.init(0, 0.0014 * s, 0), Vec3.init(0, -0.0020 * s, 0.0005 * s), r.x * 0.84, r.x * 0.62);
            },
            .capitate => {
                b.ell(.set, 0, Vec3.init(0.0002 * s, 0.0003 * s, -0.0040 * s), Vec3.init(0.0041, 0.0041, 0.0045).mul(s));
                b.cone(.smin, 0.0014 * s, Vec3.init(0, 0.0002 * s, -0.0024 * s), Vec3.init(0, 0.0002 * s, 0.0022 * s), 0.0035 * s, 0.0043 * s);
                b.box(.smin, 0.0014 * s, Vec3.init(0, 0.0002 * s, 0.0028 * s), Vec3.init(0.0029, 0.0031, 0.0028).mul(s), 0.0016 * s);
            },
            .hamate => {
                b.cone(.set, 0, Vec3.init(0.0014 * s, 0.0006 * s, -0.0030 * s), Vec3.init(-0.0008 * s, 0.0003 * s, 0.0022 * s), 0.0035 * s, 0.0045 * s);
                b.box(.smin, 0.0015 * s, Vec3.init(0, 0.0005 * s, 0.0008 * s), Vec3.init(0.0032, 0.0030, 0.0032).mul(s), 0.0016 * s);
                b.coneGroup(.smin, 0.0014 * s, 0.0012 * s, &.{ Vec3.init(0.0008 * s, -0.0015 * s, 0.0010 * s), Vec3.init(0.0020 * s, -0.0062 * s, 0.0018 * s), Vec3.init(0.0042 * s, -0.0074 * s, 0.0024 * s) }, &.{ 0.0028 * s, 0.0021 * s, 0.0018 * s });
            },
        }
        return c;
    }

    fn eval(self: CarpalCtx, p: Vec3) f32 {
        return bs.evalSdfOps(self.ops.slice(), 1e6, p);
    }
};

const MetacarpalProfile = struct { r_shaft: f32, r_base: f32, r_head: f32, is_thumb: bool, digit_idx: u8 = 0 };

fn evalMetacarpal(self: MetacarpalProfile, t: f32, theta: f32) [2]f32 {
    const c = @cos(theta);
    const s = @sin(theta);
    const base_f = std.math.pow(f32, @max(0.0, 1.0 - t / 0.24), 1.65);
    const mid_waist = 1.0 - 0.14 * @sin(bs.clamp01((t - 0.14) / 0.64) * std.math.pi);
    const neck_pinch = 1.0 - 0.18 * @exp(-std.math.pow(f32, (t - 0.76) / 0.085, 2.0));
    const head_f = bs.smoothstep(0.76, 0.94, t);
    const tip_round = 1.0 - 0.12 * bs.smoothstep(0.92, 1.0, t);
    var ru = (self.r_shaft * mid_waist * neck_pinch) + (self.r_base * 1.06 - self.r_shaft * mid_waist) * base_f + (self.r_head * 1.02 - self.r_shaft * neck_pinch) * head_f;
    var rv = (self.r_shaft * 0.96 * mid_waist * neck_pinch) + (self.r_base * 1.02 - self.r_shaft * 0.96 * mid_waist) * base_f + (self.r_head * 1.18 - self.r_shaft * 0.96 * neck_pinch) * head_f;
    if (self.is_thumb) {
        ru *= 1.18;
        rv *= 0.86;
    }
    const sq_base = 1.0 + 0.11 * base_f * @cos(4.0 * theta);
    const dorsal_flat: f32 = if (s > 0.0) 1.0 - 0.15 * (1.0 - head_f) * s * s else 1.0 + 0.08 * (1.0 - head_f) * s * s;
    const u_shift: f32 = if (self.digit_idx == 4) -0.14 * self.r_base * base_f else if (self.digit_idx == 2) 0.08 * self.r_base * base_f else 0.0;
    const v_shift = -0.15 * self.r_head * head_f + (if (self.digit_idx == 2) 0.12 * self.r_base * base_f else 0.0);
    return .{ c * ru * sq_base * (1.0 + 0.06 * head_f * @cos(2.0 * theta)) * tip_round + u_shift, s * rv * sq_base * dorsal_flat * tip_round + v_shift };
}

const PhalanxKind = enum { proximal, middle, distal };
const PhalanxProfile = struct { r_shaft: f32, kind: PhalanxKind, is_thumb: bool };

fn evalPhalanx(self: PhalanxProfile, t: f32, theta: f32) [2]f32 {
    const c = @cos(theta);
    const s = @sin(theta);
    const base_f = std.math.pow(f32, @max(0.0, 1.0 - t / 0.25), 1.55);
    if (self.kind == .distal) {
        const tuft_f = bs.smoothstep(0.60, 0.88, t);
        const waist = 1.0 - 0.30 * @exp(-std.math.pow(f32, (t - 0.46) / 0.16, 2.0));
        const base_w: f32 = if (self.is_thumb) 1.76 else 1.68;
        const tuft_w: f32 = if (self.is_thumb) 1.46 else 1.38;
        const tuft_round = 1.0 - 0.05 * bs.smoothstep(0.94, 1.0, t);
        var ru = self.r_shaft * (waist + (base_w - waist) * base_f + (tuft_w - waist) * tuft_f);
        var rv = self.r_shaft * (0.76 * waist + (1.16 - 0.76 * waist) * base_f + (0.60 - 0.76 * waist) * tuft_f);
        if (self.is_thumb) {
            ru *= 1.16;
            rv *= 0.90;
        }
        return .{ c * ru * (1.0 + 0.08 * base_f * @cos(4.0 * theta)) * tuft_round, s * rv * (if (s < 0.0) @as(f32, 0.78) else 1.04) * tuft_round };
    }
    const head_f = bs.smoothstep(0.73, 0.93, t);
    const tip_round = 1.0 - 0.10 * bs.smoothstep(0.92, 1.0, t);
    const base_w: f32 = if (self.kind == .proximal) 1.68 else 1.60;
    const base_d: f32 = if (self.kind == .proximal) 1.24 else 1.18;
    const head_w: f32 = if (self.kind == .proximal) 1.48 else 1.42;
    const head_d: f32 = if (self.kind == .proximal) 1.08 else 1.04;
    const shaft_w = (1.0 - 0.16 * @sin(bs.clamp01((t - 0.10) / 0.72) * std.math.pi)) * (1.0 - 0.14 * @exp(-std.math.pow(f32, (t - 0.72) / 0.085, 2.0)));
    var ru = self.r_shaft * (shaft_w + (base_w - shaft_w) * base_f + (head_w - shaft_w) * head_f);
    var rv = self.r_shaft * (0.82 * shaft_w + (base_d - 0.82 * shaft_w) * base_f + (head_d - 0.82 * shaft_w) * head_f);
    if (self.is_thumb) {
        ru *= 1.14;
        rv *= 0.94;
    }
    return .{ c * ru * (1.0 + 0.15 * head_f * c * c + 0.07 * base_f * @cos(4.0 * theta)) * tip_round, s * rv * (1.0 - 0.26 * head_f * s * s) * (if (s < 0.0) 0.72 + 0.16 * head_f else 1.04) * tip_round - 0.08 * self.r_shaft * head_f };
}

fn handPt(origin: Vec3, ax_r: Vec3, ax_d: Vec3, ax_l: Vec3, cr: f32, cd: f32, cl: f32) Vec3 {
    return origin.add(ax_r.mul(cr)).add(ax_d.mul(cd)).add(ax_l.mul(cl));
}

fn rotPalmar(fwd: Vec3, dors: Vec3, ang: f32) Vec3 {
    return fwd.mul(@cos(ang)).add(dors.mul(-@sin(ang))).norm();
}

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*anchors_mod.OsteoAnchors) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const br = k * (1.0 + 0.12 * sp.sex) * (1.0 - 0.10 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const real_w = 1.0 + 0.09 * (1.0 - sp.stylize_anime);
    const clav_c = std.math.clamp(sp.bone_params.clavicle_curve, 0.35, 1.85);
    const j = atlas.bind_joints;
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = anchors_mod.sideIdx(side);
        const b_cl: Bone = if (side > 0) .clavicle_l else .clavicle_r;
        const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
        const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
        const b_hd: Bone = if (side > 0) .hand_l else .hand_r;
        const sh = j[@backingInt(b_ua)];
        const el = j[@backingInt(b_fa)];
        const wr = j[@backingInt(b_hd)];
        const st_scale = k * (1.0 + 0.14 * sp.sex) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50) * (0.88 + 0.14 * sp.sex);
        const p_clav_med = Vec3.init(side * 0.0204 * st_scale, sp.y_clavicle - 0.001 * k + (0.0004 - 0.0045 * sp.stylize_anime) * k, sp.sternumTopZ() + (0.0008 - 0.0045 * sp.stylize_anime) * k);
        const p_hum_prox = sh.add(Vec3.init(-side * (0.002 + 0.005 * sp.stylize_anime) * k, (-0.0150 + 0.0075 * sp.stylize_anime) * k, -0.002 * k));
        const h_vec = el.sub(p_hum_prox);
        const h_len = @max(bs.vecLen(h_vec), 0.12);
        const hum_xform = bs.BoneFrame.fromLimbSegment(atlas, b_ua, p_hum_prox, el, Vec3.init(0, 0, 1), side);
        const hum_head_bind = hum_xform.toBind(Vec3.init(-0.0094 * br, -0.0015 * k, -0.0028 * br));
        const glenoid_bind = hum_head_bind.add(hum_xform.ux.mul(-0.0190 * br)).add(Vec3.init(0.0, -0.0006 * k, -0.0090 * br));
        const y_acro_roof = hum_head_bind.y + 0.0198 * br * (0.98 + 0.04 * real_w) + (0.0072 - 0.0018 * sp.stylize_anime) * k + 0.0044 * br;
        const p_ac_joint = Vec3.init(hum_head_bind.x + side * (0.0024 - 0.0035 * sp.stylize_anime) * br, y_acro_roof - 0.0004 * k, hum_head_bind.z + (0.0048 - 0.0030 * sp.stylize_anime) * br);
        const cl_vec = p_ac_joint.sub(p_clav_med);
        const cl_len = @max(bs.vecLen(cl_vec), 0.05);
        const cl_ux = cl_vec.mul(1.0 / cl_len);
        const cl_uy = Vec3.init(0, 1, 0).sub(cl_ux.mul(cl_ux.y)).norm();
        var cl_uz = Vec3.init(0, 0, 1).sub(cl_ux.mul(cl_ux.z)).sub(cl_uy.mul(cl_uy.z));
        cl_uz = if (cl_uz.dot(cl_uz) < 1e-6) Vec3.init(0, 0, 1) else cl_uz.norm();
        if (cl_uz.z < 0.0) cl_uz = cl_uz.mul(-1.0);
        const cl_xform = bs.BoneFrame.fromAxes(atlas, b_cl, p_clav_med, cl_ux, cl_uy, cl_uz);
        const cl_ctx = makeClavicleCtx(cl_len, k, br, sp.sex, sp.stylize_anime, clav_c);
        try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-0.018 * br, -0.022 * br, -0.036 * k), Vec3.init(cl_len + 0.018 * br, 0.024 * br, 0.044 * k), 40, 16, 20, &cl_ctx, evalClavicle, cl_xform, bs.BoneFrame.map, 2, cl_xform.needsFlip(), .bone);
        var cl_pts: [7]Vec3 = undefined;
        var cl_ru: [7]f32 = undefined;
        for (0..7) |i| {
            const t = @as(f32, @floatFromInt(i)) / 6.0;
            cl_pts[i] = cl_xform.map(clavCenterAt(cl_ctx, t));
            cl_ru[i] = (0.008 + 0.003 * @abs(t - 0.5)) * br;
        }
        try bs.addBoneProxy(scene, "b_clavicle", &cl_pts, &cl_ru, &@as([7]f32, @splat(0.007 * br)), Vec3.init(0, 1, 0));
        if (anchors) |anc| anc.clavicle_curve[si] = cl_pts;
        {
            const v_sup_b = Vec3.init(side * (0.044 + 0.007 * sp.sex) * k * (1.0 - 0.06 * sp.stylize_anime), sp.y_clavicle + (0.013 - 0.007 * sp.stylize_anime) * k, -sp.chest_rz * (0.68 + 0.02 * sp.stylize_anime));
            const v_inf_b = Vec3.init(side * (0.053 + 0.009 * sp.sex) * k * (1.0 - 0.06 * sp.stylize_anime), sp.y_underbust + 0.032 * k, -sp.chest_rz * (0.82 + 0.02 * sp.stylize_anime));
            const v_neck_b = glenoid_bind.add(Vec3.init(-side * 0.014 * br, -0.003 * k, -0.010 * br));
            const sc_x = v_neck_b.sub(lerpV(v_inf_b, v_sup_b, 0.54)).norm();
            const sc_y = bs.projectPerp(v_sup_b.sub(v_inf_b), sc_x).norm();
            var sc_z = sc_x.cross(sc_y).norm();
            if (sc_z.z > 0.0) sc_z = sc_z.mul(-1.0);
            const sc_xform = bs.BoneFrame.fromAxes(atlas, b_cl, v_sup_b.add(v_inf_b).add(v_neck_b).mul(1.0 / 3.0), sc_x, sc_y, sc_z);
            const l_sup = sc_xform.bindToLocal(v_sup_b);
            const l_inf = sc_xform.bindToLocal(v_inf_b);
            const l_neck = sc_xform.bindToLocal(v_neck_b);
            const cor_k = 1.0 - 0.35 * sp.stylize_anime;
            const cor_base_b = glenoid_bind.add(Vec3.init(-side * 0.010 * br, 0.010 * k, 0.005 * br));
            const cor_knee_b = cor_base_b.add(Vec3.init(-side * 0.003 * br, 0.011 * k * cor_k, 0.014 * br * cor_k));
            const sc_ctx = makeScapulaCtx(Vec3.init(l_sup.x, l_sup.y, 0), Vec3.init(lerpV(l_sup, l_inf, 0.205).x - 0.0055 * k, lerpV(l_sup, l_inf, 0.205).y, 0), Vec3.init(l_inf.x, l_inf.y, 0), Vec3.init(l_neck.x, l_neck.y, 0), sc_xform.bindToLocal(glenoid_bind), sc_xform.bindToLocal(Vec3.init(hum_head_bind.x - side * 0.005 * br, y_acro_roof - 0.0022 * k, hum_head_bind.z - 0.030 * br)), sc_xform.bindToLocal(Vec3.init(hum_head_bind.x + side * (0.0118 - 0.0045 * sp.stylize_anime) * br, y_acro_roof + 0.0002 * k, hum_head_bind.z - 0.009 * br)), sc_xform.bindToLocal(Vec3.init(p_ac_joint.x + side * (0.0114 - 0.0022 * sp.stylize_anime) * br, y_acro_roof - 0.0007 * k, p_ac_joint.z + 0.0006 * br)), sc_xform.bindToLocal(cor_base_b), sc_xform.bindToLocal(cor_knee_b), sc_xform.bindToLocal(cor_knee_b.add(Vec3.init(side * 0.022 * br * cor_k, -0.010 * k * cor_k, 0.032 * br * cor_k))), sc_xform.bindDirToLocal(hum_head_bind.sub(glenoid_bind).norm()), k, br, sp.sex);
            const sc_bb = bs.boundsOf(&sc_ctx.bb_pts);
            const pad = Vec3.init(0.022 * br, 0.022 * br, 0.024 * br);
            try bs.extractSdfMesh(mesh.gpa, mesh, sc_bb.min.sub(pad), sc_bb.max.add(pad), 42, 48, 42, &sc_ctx, evalScapula, sc_xform, bs.BoneFrame.map, 2, sc_xform.needsFlip(), .bone);
            const p_sp_med_w = sc_xform.map(sc_ctx.v_spine_med);
            const p_sp_mid_w = sc_xform.map(sc_ctx.p_acro_root);
            const p_sp_tip_w = sc_xform.map(sc_ctx.p_acro_tip);
            const sup_w = atlas.pt(b_cl, v_sup_b);
            const inf_w = atlas.pt(b_cl, v_inf_b);
            try bs.addBoneProxies(scene, &.{ bs.proxy("b_scapula_spine", .{ p_sp_med_w, p_sp_mid_w, p_sp_tip_w }, .{ 0.008 * br, 0.011 * br, 0.013 * br }, .{ 0.006 * br, 0.007 * br, 0.006 * br }, Vec3.init(0, 1, 0)), bs.proxy("b_scapula_medial", .{ sup_w, p_sp_med_w, inf_w }, .{ 0.008 * br, 0.010 * br, 0.009 * br }, .{ 0.006 * br, 0.006 * br, 0.006 * br }, Vec3.init(0, 0, -1)), bs.proxy("b_scapula_lateral", .{ inf_w, atlas.pt(b_cl, v_neck_b), atlas.pt(b_cl, glenoid_bind) }, .{ 0.009 * br, 0.011 * br, 0.014 * br }, .{ 0.007 * br, 0.009 * br, 0.012 * br }, Vec3.init(0, 0, -1)) });
            if (anchors) |anc| {
                const gl_inf_w = atlas.pt(b_cl, glenoid_bind.add(Vec3.init(0, -0.016 * br, -0.002 * br)));
                anc.scapula_spine[si] = .{ p_sp_med_w, lerpV(p_sp_med_w, p_sp_mid_w, 0.55), p_sp_mid_w, sc_xform.map(sc_ctx.p_acro_mid), p_sp_tip_w };
                anc.scapula_medial[si] = .{ sup_w, p_sp_med_w, lerpV(p_sp_med_w, inf_w, 0.35), lerpV(p_sp_med_w, inf_w, 0.70), inf_w };
                for (0..4) |li| anc.scapula_lateral[si][li] = lerpV(gl_inf_w, inf_w, @as(f32, @floatFromInt(li)) / 3.0);
                anc.glenoid_sup[si] = atlas.pt(b_cl, glenoid_bind.add(Vec3.init(0, 0.015 * br, 0)));
                anc.glenoid_inf[si] = gl_inf_w;
                anc.scapula_inf[si] = inf_w;
                anc.acromion[si] = p_sp_tip_w;
                anc.coracoid[si] = atlas.pt(b_cl, cor_knee_b.add(Vec3.init(side * 0.022 * br * cor_k, -0.010 * k * cor_k, 0.032 * br * cor_k)));
            }
        }
        const v_arm_start = mesh.verts.items.len;
        const hum_ctx = makeHumerusCtx(h_len, k, br, sp.sex, real_w);
        try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-0.044 * br, -0.028 * k, -0.028 * br), Vec3.init(0.038 * br, h_len + 0.022 * k, 0.028 * br), 28, 68, 28, &hum_ctx, SdfCtx.eval, hum_xform, bs.BoneFrame.map, 2, hum_xform.needsFlip(), .bone);
        var hu_pts: [7]Vec3 = undefined;
        var hu_ru: [7]f32 = undefined;
        var hu_rv: [7]f32 = undefined;
        for (0..7) |i| {
            const t = @as(f32, @floatFromInt(i)) / 6.0;
            hu_pts[i] = hum_xform.map(Vec3.init(0, t * h_len, 0));
            const flare = @max(0.0, 1.0 - @sin(t * std.math.pi) * 1.15);
            hu_ru[i] = (0.011 + 0.013 * flare) * br;
            hu_rv[i] = (0.011 + 0.009 * flare) * br;
        }
        try bs.addBoneProxy(scene, "b_humerus", &hu_pts, &hu_ru, &hu_rv, Vec3.init(0, 0, 1));
        if (anchors) |anc| {
            bs.applyFrameAnchors(hum_xform, &.{ .{ .dst = &anc.hum_head[si], .lp = Vec3.init(-0.0094 * br, -0.0015 * k, -0.0028 * br) }, .{ .dst = &anc.hum_greater_tub[si], .lp = Vec3.init(0.0155 * br, 0.004 * k, -0.004 * br) }, .{ .dst = &anc.hum_lesser_tub[si], .lp = Vec3.init(-0.0042 * br, 0.0085 * k, 0.0165 * br) }, .{ .dst = &anc.bicipital_groove[si], .lp = Vec3.init(0.0025 * br, 0.036 * k, 0.0125 * br) }, .{ .dst = &anc.deltoid_tub[si], .lp = Vec3.init(0.0105 * br, h_len * 0.41, 0.002 * br) }, .{ .dst = &anc.hum_lat_supra[si], .lp = Vec3.init(0.0155 * br, h_len * 0.78, -0.001 * br) }, .{ .dst = &anc.hum_med_epi[si], .lp = Vec3.init(-0.0310 * br, h_len - 0.0062 * k, -0.0025 * br) }, .{ .dst = &anc.hum_lat_epi[si], .lp = Vec3.init(0.0255 * br, h_len - 0.0075 * k, -0.0012 * br) } });
            bs.writeFrameLine(&anc.hum_shaft[si], hum_xform, Vec3.init(0, h_len * 0.14, 0), Vec3.init(0, h_len * 0.86, 0));
        }
        const fa_f = bs.BoneFrame.fromLimbSegment(atlas, b_fa, el, wr, Vec3.init(0, 0, 1), side);
        const ulna_prox = el.add(hum_xform.ux.mul(-0.0062 * br)).add(hum_xform.uy.mul(0.0025 * k)).add(hum_xform.uz.mul(0.0038 * br));
        const ulna_dist = wr.add(fa_f.ux.mul(0.0012 * br)).add(fa_f.uy.mul(-0.0048 * k)).add(fa_f.uz.mul(-0.0114 * br));
        const u_len = @max(bs.vecLen(ulna_dist.sub(ulna_prox)), 0.12);
        const ulna_xform = bs.BoneFrame.fromLimbSegment(atlas, b_fa, ulna_prox, ulna_dist, hum_xform.uz, side);
        const ulna_ctx = makeUlnaCtx(u_len, k, br, sp.sex, real_w);
        try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-0.018 * br, -0.027 * k, -0.024 * br), Vec3.init(0.019 * br, u_len + 0.017 * k, 0.022 * br), 22, 58, 22, &ulna_ctx, SdfCtx.eval, ulna_xform, bs.BoneFrame.map, 2, ulna_xform.needsFlip(), .bone);
        const u_ru = [_]f32{ 0.011 * br, 0.008 * br, 0.007 * br, 0.008 * br };
        try bs.addBoneProxy(scene, "b_ulna", &[_]Vec3{ ulna_xform.map(Vec3.init(0, -0.015 * k, -0.010 * br)), ulna_xform.map(Vec3.init(-0.002 * br, u_len * 0.35, -0.004 * br)), ulna_xform.map(Vec3.init(-0.001 * br, u_len * 0.72, -0.002 * br)), ulna_xform.map(Vec3.init(0, u_len, 0)) }, &u_ru, &u_ru, Vec3.init(0, 0, 1));
        const rad_prox = el.add(hum_xform.ux.mul(0.0115 * br)).add(hum_xform.uy.mul(0.0116 * k)).add(hum_xform.uz.mul(0.0056 * br));
        const rad_dist = wr.add(fa_f.ux.mul(0.0004 * br)).add(fa_f.uy.mul(-0.0018 * k)).add(fa_f.uz.mul(0.0068 * br));
        const r_len = @max(bs.vecLen(rad_dist.sub(rad_prox)), 0.12);
        const rad_xform = bs.BoneFrame.fromLimbSegment(atlas, b_fa, rad_prox, rad_dist, Vec3.init(0, 0, 1), side);
        const rad_ctx = makeRadiusCtx(r_len, k, br, sp.sex, real_w);
        try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-0.016 * br, -0.008 * k, -0.020 * br), Vec3.init(0.020 * br, r_len + 0.018 * k, 0.025 * br), 22, 58, 22, &rad_ctx, SdfCtx.eval, rad_xform, bs.BoneFrame.map, 2, rad_xform.needsFlip(), .bone);
        try bs.addBoneProxy(scene, "b_radius", &[_]Vec3{ rad_xform.map(Vec3.init(0, 0.004 * k, 0)), rad_xform.map(Vec3.init(0.005 * br, r_len * 0.36, 0.003 * br)), rad_xform.map(Vec3.init(0.006 * br, r_len * 0.65, 0.004 * br)), rad_xform.map(Vec3.init(0, r_len, 0.004 * br)) }, &.{ 0.010 * br, 0.007 * br, 0.008 * br, 0.013 * br }, &.{ 0.010 * br, 0.007 * br, 0.008 * br, 0.009 * br }, Vec3.init(0, 0, 1));
        if (anchors) |anc| {
            bs.applyFrameAnchors(ulna_xform, &.{ .{ .dst = &anc.olecranon[si], .lp = Vec3.init(0.0, -0.0165 * k, -0.0145 * br) }, .{ .dst = &anc.ulna_coronoid[si], .lp = Vec3.init(-0.0005 * br, 0.0235 * k, 0.0095 * br) }, .{ .dst = &anc.ulnar_styloid[si], .lp = Vec3.init(0.0032 * br, u_len + 0.0072 * k, -0.0062 * br) } });
            bs.writeFrameLine(&anc.ulna_shaft[si], ulna_xform, Vec3.init(-0.0025 * br, u_len * 0.08, -0.0065 * br), Vec3.init(-0.0025 * br, u_len * 0.92, -0.0065 * br));
            bs.applyFrameAnchors(rad_xform, &.{ .{ .dst = &anc.radial_tub[si], .lp = Vec3.init(-0.0075 * br, 0.027 * k, 0.0065 * br) }, .{ .dst = &anc.radial_styloid[si], .lp = Vec3.init(0.0010 * br, r_len + 0.0098 * k, 0.0155 * br) } });
            bs.writeFrameLine(&anc.radius_shaft[si], rad_xform, Vec3.init(0.0055 * br, r_len * 0.12, 0.0032 * br), Vec3.init(0.0055 * br, r_len * 0.90, 0.0032 * br));
        }
        bs.stampPart(mesh, v_arm_start, if (side > 0) .arm_l else .arm_r);
        const v_hand_start = mesh.verts.items.len;
        const h_dist = fa_f.uy.add(Vec3.init(side * 0.14, -0.05, 0.08)).norm();
        const h_dors = Vec3.init(0, 0, 1).cross(h_dist).mul(side).norm();
        const h_rad = h_dist.cross(h_dors).mul(side).norm();
        const hsl = (sp.hand_len * (0.82 - 0.20 * sp.stylize_anime)) / 0.177;
        const hw = hsl * (0.82 - 0.18 * sp.stylize_anime + 0.08 * sp.sex);
        const hrob = 1.0 + 0.12 * (1.0 - sp.stylize_anime);
        const curl_k = 1.0 - 0.84 * sp.stylize_anime;
        const CarpalDef = struct { kind: CarpalKind, pos: [3]f32, rad: [3]f32, grid: usize };
        const carpals = [8]CarpalDef{ .{ .kind = .scaphoid, .pos = .{ 0.0128, -0.0008, 0.0094 }, .rad = .{ 0.0060, 0.0050, 0.0062 }, .grid = 13 }, .{ .kind = .lunate, .pos = .{ 0.0012, 0.0018, 0.0068 }, .rad = .{ 0.0054, 0.0047, 0.0048 }, .grid = 13 }, .{ .kind = .triquetrum, .pos = .{ -0.0096, 0.0006, 0.0084 }, .rad = .{ 0.0054, 0.0047, 0.0048 }, .grid = 13 }, .{ .kind = .pisiform, .pos = .{ -0.0118, -0.0072, 0.0090 }, .rad = .{ 0.0042, 0.0038, 0.0046 }, .grid = 11 }, .{ .kind = .trapezium, .pos = .{ 0.0178, -0.0022, 0.0198 }, .rad = .{ 0.0056, 0.0050, 0.0054 }, .grid = 13 }, .{ .kind = .trapezoid, .pos = .{ 0.0084, 0.0014, 0.0204 }, .rad = .{ 0.0045, 0.0044, 0.0044 }, .grid = 12 }, .{ .kind = .capitate, .pos = .{ -0.0006, 0.0020, 0.0188 }, .rad = .{ 0.0054, 0.0052, 0.0082 }, .grid = 14 }, .{ .kind = .hamate, .pos = .{ -0.0110, -0.0004, 0.0196 }, .rad = .{ 0.0054, 0.0050, 0.0058 }, .grid = 14 } };
        for (carpals) |cp| {
            const c_xform = bs.BoneFrame.fromAxes(atlas, b_hd, handPt(wr, h_rad, h_dors, h_dist, cp.pos[0] * hw, cp.pos[1] * hw, cp.pos[2] * hsl), h_rad, h_dors, h_dist);
            const c_rad = Vec3.init(cp.rad[0] * hw * hrob, cp.rad[1] * hw * hrob, cp.rad[2] * hsl * hrob);
            const half_ext = Vec3.init(cp.rad[0] * hw * hrob + 0.0042 * hw, cp.rad[1] * hw * hrob + (if (cp.kind == .hamate) 0.0088 * hw else 0.0044 * hw), cp.rad[2] * hsl * hrob + 0.0044 * hsl);
            try bs.extractSdfMesh(mesh.gpa, mesh, half_ext.mul(-1.0), half_ext, cp.grid, cp.grid, cp.grid, CarpalCtx.make(cp.kind, c_rad, hw * hrob), CarpalCtx.eval, c_xform, bs.BoneFrame.map, 2, c_xform.needsFlip(), .bone);
        }
        const th_base = handPt(wr, h_rad, h_dors, h_dist, 0.0190 * hw, (-0.0044 + 0.0035 * sp.stylize_anime) * hw, (0.0228 + 0.012 * sp.stylize_anime) * hsl);
        const th_mc_dir = h_rad.mul(0.50).add(h_dors.mul(-0.34 * curl_k)).add(h_dist.mul(0.796)).norm();
        const th_dors = bs.projectPerp(h_dors.mul(0.72).add(h_rad.mul(0.69)), th_mc_dir).norm();
        const th_palm = th_dors.mul(-1.0);
        const th_mcp = th_base.add(th_mc_dir.mul(0.042 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
        const r_mc1 = 0.0046 * hw * hrob;
        try bs.addAtlasArcTube(mesh, atlas, b_hd, th_base.add(th_mc_dir.mul(0.0046 * hw * (1.0 - 0.65 * sp.stylize_anime))), th_mcp.sub(th_mc_dir.mul(0.0024 * hw)), th_dors, 0.0018 * hsl, 16, 14, MetacarpalProfile{ .r_shaft = r_mc1, .r_base = r_mc1 * 1.62, .r_head = r_mc1 * 1.54, .is_thumb = true, .digit_idx = 0 }, evalMetacarpal, .bone);
        const th_p_dir = th_mc_dir.mul(0.95).add(th_palm.mul(0.20 * curl_k)).add(h_rad.mul(-0.14)).norm();
        const th_p_j1 = th_mcp.add(th_p_dir.mul(0.0038 * hsl)).add(th_p_dir.mul(0.0275 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
        try bs.addAtlasArcTube(mesh, atlas, b_hd, th_mcp.add(th_p_dir.mul(0.0050 * hw)), th_p_j1.sub(th_p_dir.mul(0.0016 * hw)), bs.projectPerp(th_dors, th_p_dir).norm(), 0.0011 * hsl, 14, 12, PhalanxProfile{ .r_shaft = 0.0038 * hw * hrob, .kind = .proximal, .is_thumb = true }, evalPhalanx, .bone);
        const th_d_dir = th_p_dir.mul(0.95).add(th_palm.mul(0.28 * curl_k)).norm();
        const th_d_j1 = th_p_j1.add(th_d_dir.mul(0.0032 * hsl)).add(th_d_dir.mul(0.0195 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
        try bs.addAtlasArcTube(mesh, atlas, b_hd, th_p_j1.add(th_d_dir.mul(0.0041 * hw)), th_d_j1.sub(th_d_dir.mul(0.0012 * hw)), bs.projectPerp(th_dors, th_d_dir).norm(), 0.0005 * hsl, 12, 12, PhalanxProfile{ .r_shaft = 0.0034 * hw * hrob, .kind = .distal, .is_thumb = true }, evalPhalanx, .bone);
        const th_r = [_]f32{ 0.008 * hw, 0.007 * hw, 0.006 * hw, 0.005 * hw };
        try bs.addBoneProxy(scene, "b_hand_ray", &[_]Vec3{ atlas.pt(b_hd, th_base), atlas.pt(b_hd, th_mcp), atlas.pt(b_hd, th_p_j1), atlas.pt(b_hd, th_d_j1) }, &th_r, &th_r, Vec3.init(0, 0, 1));
        const FingerSpec = struct { mc_base: [3]f32, mc_head: [3]f32, r_mc: f32, lens: [3]f32, r_p: f32, splay: f32, flex: [3]f32 };
        const fingers = [4]FingerSpec{ .{ .mc_base = .{ 0.0092, 0.0006, 0.0258 }, .mc_head = .{ 0.0182, 0.0004, 0.0865 }, .r_mc = 0.0036, .lens = .{ 0.0365, 0.0220, 0.0155 }, .r_p = 0.0033, .splay = 0.07, .flex = .{ 0.16, 0.24, 0.14 } }, .{ .mc_base = .{ -0.0002, 0.0020, 0.0262 }, .mc_head = .{ 0.0042, 0.0024, 0.0888 }, .r_mc = 0.0037, .lens = .{ 0.0410, 0.0255, 0.0165 }, .r_p = 0.0034, .splay = 0.01, .flex = .{ 0.21, 0.28, 0.17 } }, .{ .mc_base = .{ -0.0082, 0.0008, 0.0260 }, .mc_head = .{ -0.0090, 0.0004, 0.0820 }, .r_mc = 0.0034, .lens = .{ 0.0375, 0.0235, 0.0160 }, .r_p = 0.0031, .splay = -0.05, .flex = .{ 0.26, 0.33, 0.20 } }, .{ .mc_base = .{ -0.0150, -0.0014, 0.0252 }, .mc_head = .{ -0.0208, -0.0026, 0.0758 }, .r_mc = 0.0032, .lens = .{ 0.0295, 0.0176, 0.0148 }, .r_p = 0.0028, .splay = -0.11, .flex = .{ 0.31, 0.38, 0.23 } } };
        const ph_kinds = [3]PhalanxKind{ .proximal, .middle, .distal };
        const ph_off_l = [3]f32{ 0.0044, 0.0034, 0.0029 };
        const ph_r_mul = [3]f32{ 1.0, 0.86, 0.74 };
        const ph_bow = [3]f32{ 0.0013, 0.0009, 0.0004 };
        const ph_n = [3]usize{ 14, 14, 12 };
        for (fingers, 0..) |f, fi| {
            const mc0 = handPt(wr, h_rad, h_dors, h_dist, f.mc_base[0] * hw, f.mc_base[1] * hw, f.mc_base[2] * hsl);
            const mc1 = handPt(wr, h_rad, h_dors, h_dist, f.mc_head[0] * hw, f.mc_head[1] * hw, f.mc_head[2] * hsl);
            const mc_dir = mc1.sub(mc0).norm();
            const r_mc_s = f.r_mc * hw * hrob;
            const r_mc_b = r_mc_s * 1.76;
            const r_mc_h = r_mc_s * 1.80;
            try bs.addAtlasArcTube(mesh, atlas, b_hd, mc0.add(mc_dir.mul(0.76 * r_mc_b)), mc1.sub(mc_dir.mul(0.42 * r_mc_h)), bs.projectPerp(h_dors, mc_dir).norm(), 0.0025 * hsl, 16, 14, MetacarpalProfile{ .r_shaft = r_mc_s, .r_base = r_mc_b, .r_head = r_mc_h, .is_thumb = false, .digit_idx = @intCast(fi + 1) }, evalMetacarpal, .bone);
            const f_base_dir = h_dist.add(h_rad.mul(f.splay)).norm();
            const f_dors0 = bs.projectPerp(h_dors, f_base_dir).norm();
            var ray_pts: [5]Vec3 = undefined;
            ray_pts[0] = atlas.pt(b_hd, mc0);
            ray_pts[1] = atlas.pt(b_hd, mc1);
            var cur_j = mc1;
            var ang: f32 = 0.0;
            for (0..3) |pi| {
                ang += f.flex[pi] * curl_k;
                const dir = rotPalmar(f_base_dir, f_dors0, ang);
                const next_j = cur_j.add(dir.mul((f.lens[pi] + ph_off_l[pi]) * hsl));
                const r_s = f.r_p * ph_r_mul[pi] * hw * hrob;
                const off0 = if (pi == 0) 0.22 * r_mc_h + 0.88 * r_s + 0.0005 * hw else (if (pi == 1) 0.88 * r_s else 0.86 * r_s) + 0.0004 * hw;
                const off1 = if (pi == 0) 0.76 * r_s + 0.0003 * hw else if (pi == 1) 0.74 * r_s + 0.0003 * hw else 0.62 * r_s;
                try bs.addAtlasArcTube(mesh, atlas, b_hd, cur_j.add(dir.mul(off0)), next_j.sub(dir.mul(off1)), bs.projectPerp(f_dors0, dir).norm(), ph_bow[pi] * hsl, ph_n[pi], 12, PhalanxProfile{ .r_shaft = r_s, .kind = ph_kinds[pi], .is_thumb = false }, evalPhalanx, .bone);
                ray_pts[pi + 2] = atlas.pt(b_hd, next_j);
                cur_j = next_j;
            }
            const ray_r = [_]f32{ 0.007 * hw, 0.007 * hw, 0.0055 * hw, 0.0045 * hw, 0.0038 * hw };
            try bs.addBoneProxy(scene, "b_hand_ray", &ray_pts, &ray_r, &ray_r, Vec3.init(0, 0, 1));
        }
        bs.stampPart(mesh, v_hand_start, if (side > 0) .hand_l else .hand_r);
        if (anchors) |anc| {
            bs.applyAtlasAnchors(atlas, &.{ .{ .dst = &anc.carpal_volar[si], .bone = b_hd, .bind_pos = handPt(wr, h_rad, h_dors, h_dist, 0.001 * hw, -0.0075 * hw, 0.014 * hsl) }, .{ .dst = &anc.carpal_dorsal[si], .bone = b_hd, .bind_pos = handPt(wr, h_rad, h_dors, h_dist, 0.001 * hw, 0.0085 * hw, 0.014 * hsl) }, .{ .dst = &anc.pisiform[si], .bone = b_hd, .bind_pos = handPt(wr, h_rad, h_dors, h_dist, -0.0118 * hw, -0.0078 * hw, 0.0082 * hsl) }, .{ .dst = &anc.thumb_mc_base[si], .bone = b_hd, .bind_pos = th_base }, .{ .dst = &anc.thumb_mcp[si], .bone = b_hd, .bind_pos = th_mcp }, .{ .dst = &anc.pinky_mc_base[si], .bone = b_hd, .bind_pos = handPt(wr, h_rad, h_dors, h_dist, -0.0150 * hw, -0.0025 * hw, 0.0252 * hsl) }, .{ .dst = &anc.pinky_mcp[si], .bone = b_hd, .bind_pos = handPt(wr, h_rad, h_dors, h_dist, -0.0208 * hw, -0.0035 * hw, 0.0758 * hsl) } });
            for (fingers, 0..) |f, fi| {
                const mid = lerpV(handPt(wr, h_rad, h_dors, h_dist, f.mc_base[0] * hw, f.mc_base[1] * hw, f.mc_base[2] * hsl), handPt(wr, h_rad, h_dors, h_dist, f.mc_head[0] * hw, f.mc_head[1] * hw, f.mc_head[2] * hsl), 0.45);
                anc.mc_dorsal_mid[si][fi] = atlas.pt(b_hd, mid.add(h_dors.mul(0.0045 * hw)));
                anc.mc_volar_mid[si][fi] = atlas.pt(b_hd, mid.sub(h_dors.mul(0.0045 * hw)));
            }
        }
    }
}
