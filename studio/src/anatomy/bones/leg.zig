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
const lerp = bs.lerp;
const lerpV = bs.lerpV;

inline fn edge2D(px: f32, pz: f32, ax: f32, az: f32, bx: f32, bz: f32) [2]f32 {
    const ex = bx - ax;
    const ez = bz - az;
    const vx = px - ax;
    const vz = pz - az;
    const t = bs.clamp01((vx * ex + vz * ez) / @max(ex * ex + ez * ez, 1e-10));
    const qx = vx - ex * t;
    const qz = vz - ez * t;
    return .{ qx * qx + qz * qz, vx * ez - vz * ex };
}

inline fn sdTriangle2D(px: f32, pz: f32, ax: f32, az: f32, bx: f32, bz: f32, cx: f32, cz: f32) f32 {
    const e0 = edge2D(px, pz, ax, az, bx, bz);
    const e1 = edge2D(px, pz, bx, bz, cx, cz);
    const e2 = edge2D(px, pz, cx, cz, ax, az);
    const s = std.math.sign((bx - ax) * (az - cz) - (bz - az) * (ax - cx));
    return -@sqrt(@min(e0[0], @min(e1[0], e2[0]))) * std.math.sign(@min(s * e0[1], @min(s * e1[1], s * e2[1])));
}

const FemurCtx = struct { k: f32, rob: f32, kn_w: f32, kn_r: f32, shaft_len: f32, p_kn: Vec3, w_lat: Vec3, w_up: Vec3, w_ant: Vec3, prox_ops: bs.OpBuf(32), dist_ops: bs.OpBuf(16), cut_ops: bs.OpBuf(4) };

fn makeFemurCtx(k: f32, rob: f32, sex: f32, hr: f32, kw: f32, kr: f32, L: f32, p_head: Vec3, p_troch: Vec3, p_kn: Vec3, w_lat: Vec3, w_up: Vec3, w_ant: Vec3) FemurCtx {
    const m_crisp = 0.85 + 0.30 * sex;
    var po: bs.OpBuf(32) = .{};
    po.sph(.set, 0, p_head, hr);
    po.sph(.sub, 0.0022 * k, p_head.add(w_lat.mul(-hr * 0.90)).add(w_up.mul(-hr * 0.16)).add(w_ant.mul(-hr * 0.24)), hr * 0.26);
    const neck_root = Vec3.init(0.0025 * k, L - 0.0145 * k, -0.0010 * k);
    po.push();
    po.fcap(.set, 0, lerpV(p_head, neck_root, 0.27), lerpV(p_head, neck_root, 0.56), w_ant, hr * 0.59, hr * 0.55, hr * 0.48, hr * 0.45);
    po.fcap(.smin, 0.0052 * k, lerpV(p_head, neck_root, 0.56), neck_root, w_ant, hr * 0.55, hr * 0.80, hr * 0.45, hr * 0.62);
    po.fcap(.smin, 0.0058 * k, lerpV(p_head, neck_root, 0.48).add(w_up.mul(-hr * 0.34)).add(w_ant.mul(-0.0012 * k)), Vec3.init(-0.0062 * k * rob, L - 0.034 * k, -0.0025 * k), w_ant, hr * 0.42, 0.0118 * k * rob, hr * 0.36, 0.0100 * k);
    po.pop(.smin, 0.0026 * k);
    const gt_lat_c = p_troch.add(Vec3.init(0.0004 * k, -0.0122 * k, -0.0018 * k));
    const gt_apex = p_troch.add(Vec3.init(-0.0072 * k, 0.0046 * k, -0.0058 * k));
    const gt_frame = bs.makeFrame(Vec3.init(-0.36, 0.91, -0.20), Vec3.init(0, 0, 1));
    po.push();
    po.boxF(.set, 0, p_troch.add(Vec3.init(-0.0004 * k, -0.0115 * k, -0.0022 * k)), gt_frame.ux, gt_frame.uy, gt_frame.uz, Vec3.init(0.0054 * k * rob, 0.0076 * k, 0.0086 * k), 0.0082 * k / (0.94 + 0.10 * m_crisp));
    po.fcap(.smin, 0.0058 * k, Vec3.init(0.0038 * k, L - 0.029 * k, -0.0015 * k), gt_lat_c, w_ant, 0.0122 * k * rob, 0.0132 * k * rob, 0.0118 * k, 0.0136 * k);
    po.fcap(.smin, 0.0056 * k, gt_lat_c, gt_apex, w_ant, 0.0120 * k * rob, 0.0082 * k * rob, 0.0128 * k, 0.0094 * k);
    po.cone(.smin, 0.0062 * k, p_troch.add(Vec3.init(0.0030 * k * rob, -0.0185 * k, 0.0042 * k)), Vec3.init(0.0048 * k * rob, L - 0.046 * k, -0.0035 * k), 0.0062 * k, 0.0058 * k);
    po.pop(.smin, 0.0066 * k);
    po.ell(.sub, 0.0042 * k, lerpV(p_head, gt_apex, 0.63).add(w_up.mul(0.0160 * k)), Vec3.init(0.0088 * k, 0.0082 * k, 0.0155 * k));
    const p_ltroch = Vec3.init(-0.0148 * k * rob, L - 0.036 * k, -0.0128 * k);
    po.push();
    po.cone(.set, 0, Vec3.init(-0.0042 * k, L - 0.031 * k, -0.0045 * k), p_ltroch, 0.0118 * k * rob, 0.0068 * k * rob);
    po.cone(.smin, 0.0050 * k, p_ltroch.add(Vec3.init(0.0025 * k, -0.002 * k, 0.002 * k)), Vec3.init(-0.0035 * k, L - 0.072 * k, -0.0095 * k), 0.0072 * k, 0.0042 * k);
    po.pop(.smin, 0.0066 * k);
    const crest_top = p_troch.add(Vec3.init(-0.0028 * k, -0.0025 * k, -0.0118 * k));
    const crest_mid = lerpV(crest_top, p_ltroch, 0.45).add(Vec3.init(0.0005 * k, 0.0, -0.0056 * k));
    po.push();
    po.cone(.set, 0, crest_top, crest_mid, 0.0068 * k, 0.0082 * k);
    po.cone(.smin, 0.0042 * k, crest_mid, p_ltroch, 0.0082 * k, 0.0064 * k);
    po.ell(.smin, 0.0040 * k, crest_mid.add(Vec3.init(0.0005 * k, -0.001 * k, -0.0022 * k)), Vec3.init(0.0062 * k, 0.0072 * k, 0.0048 * k));
    po.pop(.smin, 0.0048 * k);
    po.cone(.smin, 0.0056 * k, p_troch.add(Vec3.init(-0.0018 * k, -0.0085 * k, 0.0112 * k)), Vec3.init(-0.0088 * k, L - 0.036 * k, 0.0072 * k), 0.0048 * k, 0.0042 * k);
    po.cone(.smin, 0.0048 * k, p_troch.add(Vec3.init(0.0015 * k, -0.025 * k, -0.0105 * k)), Vec3.init(0.0018 * k, L - 0.092 * k, -0.0115 * k), 0.0050 * k, 0.0036 * k);
    po.ell(.sub, 0.0028 * k, p_troch.add(Vec3.init(-0.0115 * k, -0.0045 * k, -0.0128 * k)), Vec3.init(0.0076 * k, 0.0098 * k, 0.0092 * k));
    var do_: bs.OpBuf(16) = .{};
    do_.ellF(.set, 0, p_kn.add(w_lat.mul(-kw * 0.54)).add(w_up.mul(0.0112 * k)).add(w_ant.mul(-0.0112 * k)), w_lat, w_up, w_ant, Vec3.init(kw * 0.48, 0.0226 * k, 0.0322 * k));
    do_.ellF(.smin, 0.0085 * k, p_kn.add(w_lat.mul(kw * 0.55)).add(w_up.mul(0.0126 * k)).add(w_ant.mul(-0.0098 * k)), w_lat, w_up, w_ant, Vec3.init(kw * 0.46, 0.0218 * k, 0.0310 * k));
    do_.push();
    do_.ellF(.set, 0, p_kn.add(w_lat.mul(kw * 0.44)).add(w_up.mul(0.0225 * k)).add(w_ant.mul(kr * 0.36)), w_lat, w_up, w_ant, Vec3.init(kw * 0.36, 0.0205 * k, kr * 0.21));
    do_.ellF(.smin, 0.0072 * k, p_kn.add(w_lat.mul(-kw * 0.41)).add(w_up.mul(0.0198 * k)).add(w_ant.mul(kr * 0.31)), w_lat, w_up, w_ant, Vec3.init(kw * 0.34, 0.0185 * k, kr * 0.19));
    do_.ellF(.smin, 0.0074 * k, p_kn.add(w_up.mul(0.025 * k)).add(w_ant.mul(kr * 0.23)), w_lat, w_up, w_ant, Vec3.init(kw * 0.64, 0.024 * k, kr * 0.22));
    do_.pop(.smin, 0.0068 * k);
    do_.push();
    do_.ellF(.set, 0, p_kn.add(w_lat.mul(-kw * 0.94)).add(w_up.mul(0.0195 * k)).add(w_ant.mul(-0.0040 * k)), w_lat, w_up, w_ant, Vec3.init(0.0092 * k, 0.0132 * k, 0.0135 * k));
    do_.ellF(.min, 0, p_kn.add(w_lat.mul(kw * 0.91)).add(w_up.mul(0.0195 * k)).add(w_ant.mul(-0.0042 * k)), w_lat, w_up, w_ant, Vec3.init(0.0084 * k, 0.0125 * k, 0.0128 * k));
    do_.ellF(.smin, 0.0060 * k, p_kn.add(w_lat.mul(-kw * 0.86)).add(w_up.mul(0.0355 * k)).add(w_ant.mul(-0.0055 * k)), w_lat, w_up, w_ant, Vec3.init(0.0056 * k, 0.0074 * k, 0.0062 * k));
    do_.pop(.smin, 0.0082 * k);
    var co: bs.OpBuf(4) = .{};
    co.cone(.sub, 0.0056 * k, p_kn.add(w_lat.mul(kw * 0.02)).add(w_up.mul(0.037 * k)).add(w_ant.mul(kr * 0.67)), p_kn.add(w_lat.mul(-kw * 0.02)).add(w_up.mul(-0.003 * k)).add(w_ant.mul(kr * 0.60)), 0.0112 * k, 0.0110 * k);
    co.fcap(.sub, 0.0032 * k, p_kn.add(w_up.mul(-0.013 * k)).add(w_ant.mul(-0.028 * k)), p_kn.add(w_up.mul(0.018 * k)).add(w_ant.mul(-0.017 * k)), w_lat, 0.0175 * k, 0.0142 * k, kw * 0.25, kw * 0.23);
    co.ellF(.sub, 0.0028 * k, p_kn.add(w_up.mul(0.003 * k)).add(w_ant.mul(-0.033 * k)), w_lat, w_up, w_ant, Vec3.init(kw * 0.24, 0.0195 * k, 0.0195 * k));
    return .{ .k = k, .rob = rob, .kn_w = kw, .kn_r = kr, .shaft_len = L, .p_kn = p_kn, .w_lat = w_lat, .w_up = w_up, .w_ant = w_ant, .prox_ops = po, .dist_ops = do_, .cut_ops = co };
}

fn evalFemur(ctx: *const FemurCtx, p: Vec3) f32 {
    const k = ctx.k;
    const kw = ctx.kn_w;
    const d_prox = bs.evalSdfOps(ctx.prox_ops.slice(), 1e6, p);
    const y_sh0 = 0.016 * k;
    const y_sh1 = ctx.shaft_len - 0.014 * k;
    const ts = bs.clamp01((p.y - y_sh0) / @max(y_sh1 - y_sh0, 1e-4));
    const sin_bow = @sin(std.math.pow(f32, ts, 0.86) * std.math.pi);
    const scx = (-0.0015 * k) * @sin(ts * std.math.pi) + (0.0036 * k) * bs.smoothstep(0.76, 1.0, ts);
    const scz = (-0.0018 * k) * (1.0 - ts) + (-0.0015 * k) * ts + (0.0166 * k) * sin_bow;
    const dist_flare = bs.smoothstep(0.36, 0.0, ts);
    const prox_flare = bs.smoothstep(0.72, 1.0, ts);
    const rx_sh = (0.0114 + 0.0034 * prox_flare) * k * ctx.rob + (kw * 0.90 - 0.0114 * k * ctx.rob) * dist_flare * dist_flare * (1.65 - 0.65 * dist_flare);
    const rz_sh = (0.0118 + 0.0026 * prox_flare + 0.0058 * dist_flare * dist_flare) * k * ctx.rob;
    const dx_sh = p.x - scx;
    const dz_sh = p.z - scz;
    const k0 = @sqrt((dx_sh / rx_sh) * (dx_sh / rx_sh) + (dz_sh / rz_sh) * (dz_sh / rz_sh));
    var d_cyl = (k0 - 1.0) * @min(rx_sh, rz_sh);
    if (k0 > 1e-4) {
        const k1 = @sqrt((dx_sh / (rx_sh * rx_sh)) * (dx_sh / (rx_sh * rx_sh)) + (dz_sh / (rz_sh * rz_sh)) * (dz_sh / (rz_sh * rz_sh)));
        d_cyl = k0 * (k0 - 1.0) / @max(k1, 1e-6);
    }
    const la_env = bs.smoothstep(0.03, 0.16, ts) * bs.smoothstep(0.90, 0.72, ts);
    if (la_env > 0.01) {
        const la_split_t = bs.smoothstep(0.38, 0.05, ts);
        const split_x = (kw * 0.72) * la_split_t * la_split_t;
        const la_z = scz - rz_sh * (0.94 - 0.14 * la_split_t) - (0.0038 * (1.0 - 0.68 * la_split_t)) * k * la_env;
        const la_rx = (0.0036 + 0.0028 * la_split_t) * k;
        const la_rz = (0.0050 * (1.0 - 0.50 * la_split_t)) * k * la_env + 0.0018 * k;
        const ldx_r = (p.x - (scx + split_x)) / la_rx;
        const ldx_l = (p.x - (scx - split_x)) / la_rx;
        const ldz = (p.z - la_z) / la_rz;
        d_cyl = bs.smin(d_cyl, @min((@sqrt(ldx_r * ldx_r + ldz * ldz) - 1.0) * @min(la_rx, la_rz), (@sqrt(ldx_l * ldx_l + ldz * ldz) - 1.0) * @min(la_rx, la_rz)), (0.0034 + 0.0034 * la_split_t) * k);
    }
    const pop_c = ctx.p_kn.add(ctx.w_up.mul(0.052 * k)).add(ctx.w_ant.mul(-0.029 * k));
    const d_shaft = bs.sdSub(bs.sdExtrudeY(d_cyl, p.y, y_sh0, y_sh1), bs.sdEllipsoidFrame(p, pop_c, ctx.w_lat, ctx.w_up, ctx.w_ant, Vec3.init(kw * 0.56, 0.032 * k, 0.015 * k)), 0.0085 * k);
    const d_dist = bs.evalSdfOps(ctx.dist_ops.slice(), 1e6, p);
    return bs.evalSdfOps(ctx.cut_ops.slice(), bs.smin(bs.smin(d_prox, d_shaft, 0.0095 * k), d_dist, 0.0105 * k), p);
}

const TibiaCtx = struct { k: f32, rob: f32, y_plat: f32, prox_ops: bs.OpBuf(24), soleal_ops: bs.OpBuf(4), dist_ops: bs.OpBuf(20) };

fn makeTibiaCtx(k: f32, rob: f32, L: f32, kw: f32, kr: f32, arx: f32, arz: f32, p_tub: Vec3) TibiaCtx {
    const y_plat = L - 0.0092 * k;
    var po: bs.OpBuf(24) = .{};
    po.ell(.set, 0, Vec3.init(-kw * 0.57, y_plat - 0.0122 * k, -0.0072 * k), Vec3.init(kw * 0.60, 0.0176 * k, 0.0282 * k));
    po.ellBatch(.smin, &.{ 0.0068 * k, 0.0065 * k, 0.0066 * k }, &.{ Vec3.init(kw * 0.59, y_plat - 0.0122 * k, -0.0080 * k), Vec3.init(0.001 * k, y_plat - 0.0132 * k, -0.0038 * k), Vec3.init(kw * 0.78, y_plat - 0.0165 * k, 0.0128 * k) }, &.{ Vec3.init(kw * 0.61, 0.0172 * k, 0.0270 * k), Vec3.init(kw * 0.94, 0.0160 * k, 0.0258 * k), Vec3.init(0.0084 * k, 0.0072 * k, 0.0076 * k) });
    po.fcap(.smin, 0.0092 * k, Vec3.init(0.0, y_plat - 0.017 * k, -0.004 * k), Vec3.init(-0.001 * k, y_plat - 0.064 * k, 0.0005 * k), Vec3.init(0, 0, 1), kw * 0.72, 0.0138 * k * rob, 0.0205 * k, 0.0134 * k * rob);
    po.plane(.smax, 0.0048 * k, Vec3.init(0.0, y_plat, -0.005 * k), Vec3.init(0.0, 0.994, 0.105).norm());
    po.ellBatch(.sub, &.{0.0036 * k}, &.{ Vec3.init(-kw * 0.54, y_plat + 0.0054 * k, -0.006 * k), Vec3.init(kw * 0.54, y_plat + 0.0054 * k, -0.007 * k) }, &.{ Vec3.init(kw * 0.40, 0.0092 * k, 0.0205 * k), Vec3.init(kw * 0.38, 0.0088 * k, 0.0195 * k) });
    po.ellBatch(.sub, &.{0.0075 * k}, &.{ Vec3.init(kw * 0.78, y_plat - 0.052 * k, -0.025 * k), Vec3.init(-kw * 0.78, y_plat - 0.052 * k, -0.024 * k) }, &.{ Vec3.init(kw * 0.44, 0.020 * k, 0.0145 * k), Vec3.init(kw * 0.44, 0.020 * k, 0.0140 * k) });
    po.ellBatch(.sub, &.{0.0068 * k}, &.{ Vec3.init(-kw * 0.56, y_plat - 0.052 * k, 0.024 * k), Vec3.init(kw * 0.60, y_plat - 0.052 * k, 0.025 * k) }, &.{ Vec3.init(kw * 0.34, 0.022 * k, 0.0135 * k), Vec3.init(kw * 0.34, 0.022 * k, 0.0135 * k) });
    po.push();
    po.cone(.set, 0, Vec3.init(-0.0056 * k, y_plat - 0.004 * k, -0.0055 * k), Vec3.init(-0.0046 * k, y_plat + 0.0056 * k, -0.0060 * k), 0.0068 * k, 0.0042 * k);
    po.cone(.smin, 0.0030 * k, Vec3.init(0.0056 * k, y_plat - 0.004 * k, -0.0060 * k), Vec3.init(0.0046 * k, y_plat + 0.0050 * k, -0.0065 * k), 0.0064 * k, 0.0040 * k);
    po.pop(.smin, 0.0032 * k);
    const tub_mid = Vec3.init(0.0018 * k, y_plat - 0.043 * k, @max(p_tub.z * 0.77, kr * 0.46));
    po.push();
    po.fcap(.set, 0, Vec3.init(0.0022 * k, y_plat - 0.025 * k, @max(p_tub.z * 0.72, kr * 0.42)), tub_mid, Vec3.init(0, 0, 1), 0.0076 * k * rob, 0.0084 * k * rob, 0.0074 * k, 0.0090 * k);
    po.fcap(.smin, 0.0048 * k, tub_mid, Vec3.init(0.0012 * k, y_plat - 0.076 * k, 0.0185 * k * rob), Vec3.init(1, 0, 0), 0.0092 * k, 0.0050 * k, 0.0070 * k * rob, 0.0038 * k * rob);
    po.pop(.smin, 0.0060 * k);
    var so: bs.OpBuf(4) = .{};
    const sol_mid = Vec3.init(0.0035 * k, y_plat - 0.078 * k, -0.0138 * k);
    so.cone(.set, 0, Vec3.init(kw * 0.44, y_plat - 0.038 * k, -0.0148 * k), sol_mid, 0.0052 * k, 0.0046 * k);
    so.cone(.smin, 0.0050 * k, sol_mid, Vec3.init(-0.0090 * k * rob, y_plat - 0.128 * k, -0.0108 * k), 0.0046 * k, 0.0034 * k);
    const y_plaf = 0.0120 * k;
    const mm_top = Vec3.init(-arx * 0.56, y_plaf + 0.025 * k, 0.0042 * k);
    var do_: bs.OpBuf(20) = .{};
    do_.fcap(.set, 0, Vec3.init(-0.0020 * k, y_plaf + 0.0075 * k, 0.0014 * k), Vec3.init(-0.0022 * k, y_plaf + 0.072 * k, 0.0), Vec3.init(0, 0, 1), arx * 0.89, 0.0108 * k * rob, arz * 0.59, 0.0106 * k * rob);
    do_.push();
    do_.ell(.set, 0, Vec3.init(-0.0012 * k, y_plaf + 0.0070 * k, 0.0026 * k), Vec3.init(arx * 0.90, 0.0140 * k, arz * 0.60));
    do_.fcap(.smin, 0.0058 * k, Vec3.init(-arx * 0.58, y_plaf + 0.0046 * k, arz * 0.39), Vec3.init(arx * 0.52, y_plaf + 0.0040 * k, arz * 0.34), Vec3.init(0, 1, 0), 0.0074 * k, 0.0070 * k, 0.0062 * k, 0.0058 * k);
    do_.pop(.smin, 0.0072 * k);
    do_.push();
    do_.fcap(.set, 0, mm_top, Vec3.init(-arx * 0.72, -0.0022 * k, 0.0076 * k), Vec3.init(1, 0, 0), 0.0136 * k, 0.0098 * k, 0.0080 * k, 0.0062 * k);
    do_.cone(.smin, 0.0054 * k, mm_top.add(Vec3.init(0, -0.003 * k, -0.0055 * k)), Vec3.init(-arx * 0.69, 0.0020 * k, -0.0052 * k), 0.0094 * k, 0.0072 * k);
    do_.ellBatch(.smin, &.{ 0.0056 * k, 0.0052 * k, 0.0048 * k }, &.{ Vec3.init(-arx * 0.69, y_plaf - 0.0052 * k, 0.0024 * k), Vec3.init(0.002 * k, y_plaf + 0.0005 * k, -arz * 0.42), Vec3.init(arx * 0.58, y_plaf + 0.0062 * k, arz * 0.31) }, &.{ Vec3.init(0.0086 * k, 0.0134 * k, 0.0140 * k), Vec3.init(arx * 0.56, 0.0088 * k, 0.0084 * k), Vec3.init(0.0070 * k, 0.0076 * k, 0.0068 * k) });
    do_.pop(.smin, 0.0062 * k);
    do_.cone(.sub, 0.0020 * k, Vec3.init(-arx * 0.48, y_plaf - 0.0136 * k, 0.0005 * k), Vec3.init(arx * 0.58, y_plaf - 0.0136 * k, -0.0005 * k), 0.0158 * k, 0.0162 * k);
    do_.cap(.sub, 0.0028 * k, Vec3.init(-arx * 0.74, y_plaf + 0.024 * k, -0.0124 * k), Vec3.init(-arx * 0.75, 0.0005 * k, -0.0096 * k), 0.0042 * k);
    do_.cone(.sub, 0.0022 * k, Vec3.init(arx * 0.75, y_plaf - 0.002 * k, -0.0068 * k), Vec3.init(arx * 0.77, y_plaf + 0.042 * k, -0.0068 * k), 0.0072 * k, 0.0060 * k);
    return .{ .k = k, .rob = rob, .y_plat = y_plat, .prox_ops = po, .soleal_ops = so, .dist_ops = do_ };
}

fn evalTibia(ctx: *const TibiaCtx, p: Vec3) f32 {
    const k = ctx.k;
    const d_prox = bs.evalSdfOps(ctx.prox_ops.slice(), 1e6, p);
    const d_soleal = bs.evalSdfOps(ctx.soleal_ops.slice(), 1e6, p);
    const y0 = 0.024 * k;
    const y1 = ctx.y_plat - 0.028 * k;
    const t = bs.clamp01((p.y - y0) / @max(y1 - y0, 1e-4));
    const scale_s = (0.77 + 0.30 * std.math.pow(f32, @abs(t - 0.24), 1.45) + 0.26 * bs.smoothstep(0.68, 1.0, t) + 0.32 * bs.smoothstep(0.18, 0.0, t)) * k * ctx.rob;
    const cx = (-0.0042 * k) * bs.smoothstep(0.36, 0.0, t) + (0.0020 * k) * @sin(t * std.math.pi);
    const cz = (0.0014 * k) * @sin(t * std.math.pi * 1.08);
    const crest_s = (0.0036 * k) * @sin((t - 0.30) * std.math.pi * 1.25) - (0.0062 * k) * bs.smoothstep(0.34, 0.0, t);
    var d_tri = sdTriangle2D(p.x, p.z, cx + crest_s, cz + 0.0182 * scale_s, cx - 0.0112 * scale_s, cz - 0.0108 * scale_s, cx + 0.0116 * scale_s, cz - 0.0086 * scale_s) - (0.0018 + 0.0046 * bs.smoothstep(0.24, 0.0, t) + 0.0014 * bs.smoothstep(0.84, 1.0, t)) * k;
    const pdx = (p.x - (cx + 0.0002 * k)) / (0.0108 * scale_s);
    const pdz = (p.z - (cz - 0.0092 * scale_s)) / (0.0062 * scale_s);
    d_tri = bs.smin(d_tri, (@sqrt(pdx * pdx + pdz * pdz) - 1.0) * (0.0062 * scale_s), 0.0034 * k);
    const lat_env = bs.smoothstep(0.10, 0.26, t) * bs.smoothstep(0.92, 0.72, t);
    if (lat_env > 0.01) {
        const ldx = p.x - (cx + 0.0148 * scale_s);
        const ldz = p.z - (cz + 0.0076 * scale_s);
        d_tri = bs.sdSub(d_tri, (@sqrt(ldx * ldx + ldz * ldz) - 0.0092 * scale_s) + (1.0 - lat_env) * 0.012 * k, 0.0030 * k);
    }
    const d_shaft = bs.smin(bs.sdExtrudeY(d_tri, p.y, y0, y1), d_soleal, 0.0062 * k);
    return bs.smin(bs.smin(d_prox, d_shaft, 0.0085 * k), bs.evalSdfOps(ctx.dist_ops.slice(), 1e6, p), 0.0088 * k);
}

const FibulaProfileCtx = struct { k: f32, rob: f32, side: f32 };

fn fibulaProfile(ctx: FibulaProfileCtx, t: f32, th: f32) [2]f32 {
    const k = ctx.k * ctx.rob;
    const ct = @cos(th);
    const st = @sin(th);
    const head_bulge = @exp(-std.math.pow(f32, (t - 0.046) / 0.036, 2.0));
    const apex_taper = bs.smoothstep(0.0, 0.026, t);
    const neck_pinch = 1.0 - 0.22 * @exp(-std.math.pow(f32, (t - 0.118) / 0.036, 2.0));
    const mal_bulge = @exp(-std.math.pow(f32, (t - 0.915) / 0.056, 2.0));
    const tip_taper = bs.smoothstep(1.0, 0.942, t);
    const flute = 1.0 + 0.18 * (bs.smoothstep(0.14, 0.24, t) * bs.smoothstep(0.84, 0.72, t)) * @cos(3.0 * th - ctx.side * 0.45);
    const spear_tip = bs.smoothstep(1.0, 0.922, t);
    const ru = (((0.0044 * k) * neck_pinch * (0.40 + 0.60 * apex_taper) + (0.0096 * k) * head_bulge) * flute * (0.42 + 0.58 * tip_taper) + (0.0044 * k) * mal_bulge * (0.30 + 0.70 * spear_tip)) * (if (ct * ctx.side < 0.0 and t > 0.82) @as(f32, 0.58) else 1.0);
    const rv = (((0.0052 * k) * neck_pinch * (0.40 + 0.60 * apex_taper) + (0.0104 * k) * head_bulge) * flute * (0.40 + 0.60 * tip_taper) + (0.0098 * k) * mal_bulge * (0.34 + 0.66 * spear_tip)) * (if (st < -0.52 and t > 0.86) @as(f32, 0.84) else 1.0);
    return .{ ct * ru, st * rv };
}

const BoneOps28 = struct {
    ops: bs.OpBuf(28) = .{},
    fn eval(self: *const BoneOps28, p: Vec3) f32 {
        return bs.evalSdfOps(self.ops.slice(), 1e6, p);
    }
};

fn evalPatellaSdf(ctx: *const BoneOps28, p_in: Vec3) f32 {
    return bs.evalSdfOps(ctx.ops.slice(), 1e6, Vec3.init(p_in.x, p_in.y * 0.9945 + p_in.z * 0.1045, -p_in.y * 0.1045 + p_in.z * 0.9945));
}

fn makePatellaOps(pw: f32, ph: f32, pt: f32) BoneOps28 {
    var c: BoneOps28 = .{};
    const b = &c.ops;
    b.ell(.set, 0, Vec3.init(pw * 0.05, ph * 0.24, pt * 0.14), Vec3.init(pw * 0.96, ph * 0.56, pt * 0.72));
    b.ellBatch(.smin, &.{ pt * 0.58, pt * 0.52, pt * 0.44 }, &.{ Vec3.init(pw * 0.02, -ph * 0.16, pt * 0.08), Vec3.init(-pw * 0.02, -ph * 0.56, -pt * 0.04), Vec3.init(pw * 0.04, ph * 0.50, -pt * 0.02) }, &.{ Vec3.init(pw * 0.74, ph * 0.52, pt * 0.64), Vec3.init(pw * 0.38, ph * 0.34, pt * 0.46), Vec3.init(pw * 0.84, ph * 0.26, pt * 0.58) });
    b.cone(.smin, pt * 0.42, Vec3.init(-pw * 0.08, ph * 0.46, -pt * 0.44), Vec3.init(-pw * 0.04, -ph * 0.40, -pt * 0.34), pt * 0.44, pt * 0.36);
    b.ellBatch(.sub, &.{pt * 0.32}, &.{ Vec3.init(pw * 0.60, ph * 0.08, -pt * 1.12), Vec3.init(-pw * 0.64, ph * 0.08, -pt * 1.10) }, &.{ Vec3.init(pw * 0.64, ph * 0.68, pt * 0.56), Vec3.init(pw * 0.46, ph * 0.62, pt * 0.52) });
    return c;
}

fn makeTalusOps(k: f32, fl: f32, yan: f32, arx: f32) BoneOps28 {
    const tro_w = @min(arx * 0.63, fl * 0.086);
    var c: BoneOps28 = .{};
    const b = &c.ops;
    b.cone(.set, 0, Vec3.init(-tro_w * 0.68, yan - 0.0022 * k, 0.022 * fl), Vec3.init(tro_w * 0.70, yan - 0.0022 * k, 0.020 * fl), 0.0158 * k, 0.0162 * k);
    b.cone(.smin, 0.0065 * k, Vec3.init(-tro_w * 0.56, yan - 0.0036 * k, -0.026 * fl), Vec3.init(tro_w * 0.58, yan - 0.0036 * k, -0.028 * fl), 0.0148 * k, 0.0150 * k);
    b.ell(.smin, 0.0048 * k, Vec3.init(-0.002 * fl, yan - 0.0062 * k, -0.002 * fl), Vec3.init(tro_w * 1.12, 0.0168 * k, fl * 0.092));
    b.cap(.sub, 0.0026 * k, Vec3.init(0.0, yan + 0.0168 * k, -0.075 * fl), Vec3.init(0.0, yan + 0.0168 * k, 0.075 * fl), 0.0058 * k);
    b.push();
    b.ell(.set, 0, Vec3.init(tro_w * 0.96, yan - 0.0135 * k, -0.010 * fl), Vec3.init(0.0076 * k, 0.0072 * k, 0.0102 * k));
    b.ellBatch(.min, &.{0}, &.{ Vec3.init(0.016 * fl, yan - 0.0130 * k, -0.076 * fl), Vec3.init(-0.025 * fl, yan - 0.0130 * k, -0.072 * fl) }, &.{ Vec3.init(0.0068 * k, 0.0064 * k, 0.0092 * k), Vec3.init(0.0064 * k, 0.0062 * k, 0.0086 * k) });
    b.pop(.smin, 0.0040 * k);
    b.fcap(.smin, 0.0052 * k, Vec3.init(-0.012 * fl, yan - 0.0085 * k, 0.026 * fl), Vec3.init(-0.048 * fl, yan * 0.63, 0.098 * fl), Vec3.init(0, 1, 0), 0.0154 * k, 0.0142 * k, 0.0136 * k, 0.0124 * k);
    b.ell(.smin, 0.0046 * k, Vec3.init(-0.056 * fl, yan * 0.60, 0.126 * fl), Vec3.init(0.0162 * k, 0.0140 * k, fl * 0.045));
    b.ell(.sub, 0.0026 * k, Vec3.init(0.024 * fl, yan * 0.46, 0.046 * fl), Vec3.init(0.0125 * k, 0.0074 * k, fl * 0.052));
    return c;
}

fn makeCalcaneusOps(k: f32, fl: f32, yan: f32, heel_w: f32) BoneOps28 {
    var c: BoneOps28 = .{};
    const b = &c.ops;
    b.ell(.set, 0, Vec3.init(0.002 * fl, yan * 0.43, -0.136 * fl), Vec3.init(heel_w * 1.00, yan * 0.32, fl * 0.104));
    b.push();
    b.ell(.set, 0, Vec3.init(-heel_w * 0.40, 0.0168 * k, -0.162 * fl), Vec3.init(heel_w * 0.66, 0.0110 * k, fl * 0.060));
    b.ell(.smin, 0.0054 * k, Vec3.init(heel_w * 0.44, 0.0172 * k, -0.158 * fl), Vec3.init(heel_w * 0.56, 0.0104 * k, fl * 0.056));
    b.pop(.smin, 0.0064 * k);
    b.ell(.smin, 0.0074 * k, Vec3.init(0.002 * fl, yan * 0.42, -0.194 * fl), Vec3.init(heel_w * 0.86, yan * 0.26, fl * 0.055));
    b.push();
    b.fcap(.set, 0, Vec3.init(0.004 * fl, yan * 0.39, -0.125 * fl), Vec3.init(0.044 * fl, yan * 0.47, 0.118 * fl), Vec3.init(1, 0, 0), 0.0178 * k, 0.0142 * k, heel_w * 0.94, heel_w * 0.80);
    b.push();
    b.ell(.set, 0, Vec3.init(0.008 * fl, yan * 0.58, -0.018 * fl), Vec3.init(heel_w * 0.88, 0.0118 * k, fl * 0.058));
    b.ell(.smin, 0.0046 * k, Vec3.init(0.044 * fl, yan * 0.47, 0.116 * fl), Vec3.init(heel_w * 0.80, 0.0130 * k, fl * 0.034));
    b.pop(.smin, 0.0052 * k);
    b.pop(.smin, 0.0060 * k);
    b.push();
    b.fcap(.set, 0, Vec3.init(-0.020 * fl, yan * 0.53, 0.014 * fl), Vec3.init(-0.068 * fl, yan * 0.57, 0.020 * fl), Vec3.init(0, 1, 0), fl * 0.046, fl * 0.036, 0.0082 * k, 0.0062 * k);
    b.ell(.smin, 0.0038 * k, Vec3.init(-0.064 * fl, yan * 0.57, 0.018 * fl), Vec3.init(0.0115 * k, 0.0064 * k, fl * 0.046));
    b.ell(.min, 0, Vec3.init(heel_w * 0.92, yan * 0.36, 0.028 * fl), Vec3.init(0.0042 * k, 0.0046 * k, fl * 0.028));
    b.pop(.smin, 0.0040 * k);
    b.ell(.sub, 0.0046 * k, Vec3.init(0.002 * fl, yan * 0.78, -0.120 * fl), Vec3.init(heel_w * 1.20, yan * 0.20, fl * 0.058));
    b.ell(.sub, 0.0056 * k, Vec3.init(-0.006 * fl, 0.0040 * k, 0.032 * fl), Vec3.init(0.038 * k, 0.0185 * k, fl * 0.148));
    b.cap(.sub, 0.0034 * k, Vec3.init(-0.052 * fl, yan * 0.41, -0.062 * fl), Vec3.init(-0.066 * fl, yan * 0.39, 0.068 * fl), 0.0074 * k);
    b.ell(.sub, 0.0042 * k, Vec3.init(-heel_w - 0.010 * k, yan * 0.34, -0.042 * fl), Vec3.init(0.0165 * k, 0.0132 * k, fl * 0.116));
    b.ell(.sub, 0.0028 * k, Vec3.init(0.036 * fl, yan * 0.65, 0.068 * fl), Vec3.init(0.0120 * k, 0.0076 * k, fl * 0.052));
    b.planeBatch(.smax, &.{0.0032 * k}, &.{ Vec3.init(0.052 * fl, yan * 0.44, 0.140 * fl), Vec3.init(0, 0.0058 * k, 0) }, &.{ Vec3.init(0.14, 0.0, 0.99), Vec3.init(0, -1, 0) });
    return c;
}

const MidTarsalKind = enum { navicular, cuboid, cuneiform_med, cuneiform_int, cuneiform_lat };

const MidTarsalSpec = struct { e0_c: [3]f32, e0_r: [3]f32, e1_c: [3]f32, e1_r: [3]f32, n_pl: u8, pl_k: f32, pl_p: [5][3]f32, pl_n: [5][3]f32 };

fn makeMidTarsalOps(kind: MidTarsalKind, k: f32, fl: f32, yan: f32) BoneOps28 {
    var c: BoneOps28 = .{};
    const b = &c.ops;
    const pt = struct {
        fn run(a: [3]f32, fl_: f32, yan_: f32) Vec3 {
            return Vec3.init(a[0] * fl_, yan_ * a[1], a[2] * fl_);
        }
    }.run;
    const sc = struct {
        fn run(a: [3]f32, k_: f32, fl_: f32) Vec3 {
            return Vec3.init(a[0] * k_, a[1] * k_, a[2] * fl_);
        }
    }.run;
    const mid_specs = [5]MidTarsalSpec{ .{ .e0_c = .{ -0.048, 0.62, 0.197 }, .e0_r = .{ 0.0260, 0.0155, 0.038 }, .e1_c = .{ -0.084, 0.57, 0.196 }, .e1_r = .{ 0.0135, 0.0120, 0.032 }, .n_pl = 3, .pl_k = 0.0042, .pl_p = .{ .{ -0.048, 0.62, 0.232 }, .{ -0.048, 0.78, 0.197 }, .{ -0.048, 0.45, 0.197 }, .{ 0, 0, 0 }, .{ 0, 0, 0 } }, .pl_n = .{ .{ 0.04, 0, 1.0 }, .{ -0.12, 0.94, 0.30 }, .{ 0, -1, 0 }, .{ 0, 0, 0 }, .{ 0, 0, 0 } } }, .{ .e0_c = .{ 0.076, 0.41, 0.193 }, .e0_r = .{ 0.0175, 0.0115, 0.048 }, .e1_c = .{ 0, 0, 0 }, .e1_r = .{ 0, 0, 0 }, .n_pl = 3, .pl_k = 0.0030, .pl_p = .{ .{ 0.078, 0.55, 0.193 }, .{ 0.074, 0.40, 0.144 }, .{ 0.084, 0.37, 0.242 }, .{ 0, 0, 0 }, .{ 0, 0, 0 } }, .pl_n = .{ .{ 0.36, 0.90, 0.22 }, .{ -0.14, 0, -0.99 }, .{ 0.28, 0, 0.96 }, .{ 0, 0, 0 }, .{ 0, 0, 0 } } }, .{ .e0_c = .{ -0.084, 0.64, 0.276 }, .e0_r = .{ 0.0114, 0.0116, 0.044 }, .e1_c = .{ -0.088, 0.50, 0.276 }, .e1_r = .{ 0.0122, 0.0108, 0.046 }, .n_pl = 5, .pl_k = 0.0028, .pl_p = .{ .{ -0.086, 0.74, 0.276 }, .{ -0.088, 0.57, 0.318 }, .{ -0.086, 0.57, 0.235 }, .{ -0.060, 0.57, 0.276 }, .{ -0.086, 0.39, 0.276 } }, .pl_n = .{ .{ -0.18, 0.92, 0.34 }, .{ -0.06, 0, 1 }, .{ 0, 0, -1 }, .{ 1, 0, 0 }, .{ 0, -0.97, -0.22 } } }, .{ .e0_c = .{ -0.038, 0.63, 0.260 }, .e0_r = .{ 0.0112, 0.0102, 0.029 }, .e1_c = .{ -0.038, 0.53, 0.260 }, .e1_r = .{ 0.0080, 0.0084, 0.026 }, .n_pl = 3, .pl_k = 0.0026, .pl_p = .{ .{ -0.038, 0.72, 0.260 }, .{ -0.038, 0.58, 0.286 }, .{ -0.038, 0.58, 0.235 }, .{ 0, 0, 0 }, .{ 0, 0, 0 } }, .pl_n = .{ .{ 0.08, 0.94, 0.32 }, .{ 0, 0, 1 }, .{ 0, 0, -1 }, .{ 0, 0, 0 }, .{ 0, 0, 0 } } }, .{ .e0_c = .{ 0.016, 0.56, 0.269 }, .e0_r = .{ 0.0118, 0.0102, 0.036 }, .e1_c = .{ 0.015, 0.45, 0.269 }, .e1_r = .{ 0.0086, 0.0086, 0.032 }, .n_pl = 3, .pl_k = 0.0026, .pl_p = .{ .{ 0.016, 0.65, 0.269 }, .{ 0.016, 0.50, 0.304 }, .{ 0.016, 0.50, 0.235 }, .{ 0, 0, 0 }, .{ 0, 0, 0 } }, .pl_n = .{ .{ 0.24, 0.92, 0.30 }, .{ 0, 0, 1 }, .{ 0, 0, -1 }, .{ 0, 0, 0 }, .{ 0, 0, 0 } } } };
    const ms = mid_specs[@backingInt(kind)];
    if (kind == .cuboid) {
        b.fcap(.set, 0, pt(.{ 0.060, 0.42, 0.192 }, fl, yan), pt(.{ 0.098, 0.34, 0.196 }, fl, yan), Vec3.init(0, 1, 0), fl * 0.049, fl * 0.036, 0.0114 * k, 0.0086 * k);
        b.ell(.smin, 0.0048 * k, pt(ms.e0_c, fl, yan), sc(ms.e0_r, k, fl));
    } else {
        b.ell(.set, 0, pt(ms.e0_c, fl, yan), sc(ms.e0_r, k, fl));
        b.ell(.smin, (if (kind == .navicular) 0.0046 else if (kind == .cuneiform_med) @as(f32, 0.0048) else 0.0042) * k, pt(ms.e1_c, fl, yan), sc(ms.e1_r, k, fl));
    }
    if (kind == .navicular) {
        b.ell(.smin, 0.0044 * k, pt(.{ -0.102, 0.53, 0.194 }, fl, yan), sc(.{ 0.0068, 0.0076, 0.025 }, k, fl));
        b.sph(.sub, 0.0026 * k, pt(.{ -0.056, 0.61, 0.128 }, fl, yan), fl * 0.051);
    }
    for (0..ms.n_pl) |pi| {
        const pk = if (pi == 0 and kind == .navicular) @as(f32, 0.0030) else if (pi == 0 and kind == .cuboid) 0.0044 else if ((pi == 0 or pi == 4) and kind == .cuneiform_med) (if (pi == 0) @as(f32, 0.0044) else 0.0042) else if (pi == 0 and (kind == .cuneiform_int or kind == .cuneiform_lat)) 0.0040 else ms.pl_k;
        b.plane(.smax, pk * k, pt(ms.pl_p[pi], fl, yan), Vec3.init(ms.pl_n[pi][0], ms.pl_n[pi][1], ms.pl_n[pi][2]));
    }
    if (kind == .cuboid) b.ell(.sub, 0.0024 * k, Vec3.init(0.086 * fl, 0.0105 * k, 0.198 * fl), sc(.{ 0.016, 0.0056, 0.028 }, k, fl));
    return c;
}

const RayBoneCtx = struct { r_base_u: f32, r_base_v: f32, r_mid_u: f32, r_mid_v: f32, r_head_u: f32, r_head_v: f32, is_distal_tuft: bool = false, is_mt5_styloid: bool = false, is_mt1_robust: bool = false, side: f32 = 1.0 };

fn rayBoneProfile(ctx: RayBoneCtx, t: f32, th: f32) [2]f32 {
    const ct = @cos(th);
    const st = @sin(th);
    const base_w = @exp(-std.math.pow(f32, t / 0.21, 2.0));
    const head_w = @exp(-std.math.pow(f32, (1.0 - t) / 0.21, 2.0));
    const mid_w = bs.clamp01(1.0 - base_w - head_w);
    const inv_w = 1.0 / @max(base_w + mid_w + head_w, 1e-4);
    var ru = (ctx.r_base_u * base_w + ctx.r_mid_u * mid_w + ctx.r_head_u * head_w) * inv_w;
    var rv = (ctx.r_base_v * base_w + ctx.r_mid_v * mid_w + ctx.r_head_v * head_w) * inv_w;
    if (st < 0.0) rv *= if (ctx.is_mt1_robust) 0.90 else 0.85 else if (ctx.is_mt1_robust) rv *= 1.0 + 0.12 * mid_w * st;
    if (!ctx.is_distal_tuft and head_w > 0.24) {
        ru *= 1.0 + 0.14 * head_w * (ct * ct - 0.35);
        if (st < 0.0) rv *= 1.0 + 0.12 * head_w;
    }
    if (ctx.is_distal_tuft) {
        const tuft = bs.smoothstep(0.46, 0.92, t);
        ru *= 1.0 + 0.34 * tuft;
        rv *= 1.0 - 0.18 * tuft;
    }
    if (ctx.is_mt5_styloid and t < 0.30 and ct * ctx.side > 0.15) {
        const f = (ct * ctx.side - 0.15) / 0.85;
        ru += ctx.r_base_u * 0.54 * @exp(-std.math.pow(f32, (t - 0.04) / 0.12, 2.0)) * f * f;
    }
    return .{ ct * ru, st * rv };
}

fn buildFoot26(mesh: *QuadMesh, atlas: *const LandmarkAtlas, b_ft: Bone, side: f32, k_in: f32, rob: f32, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const an = atlas.bind_joints[@backingInt(b_ft)];
    const fl = sp.foot_len;
    const yan = sp.y_ankle;
    const k = k_in * std.math.clamp(fl / (0.239 * k_in), 0.78, 1.12);
    const f_frame = bs.BoneFrame.fromUpHint(atlas, b_ft, Vec3.init(an.x, 0.0, an.z), Vec3.init(0, 1, 0), Vec3.init(0, 0, 1), side);
    const flip = side < 0.0;
    const heel_w = @min(sp.ankle_rx * 0.64, fl * 0.076);
    const tal_ctx = makeTalusOps(k, fl, yan, sp.ankle_rx);
    const cal_ctx = makeCalcaneusOps(k, fl, yan, heel_w);
    const nav_ctx = makeMidTarsalOps(.navicular, k, fl, yan);
    const cub_ctx = makeMidTarsalOps(.cuboid, k, fl, yan);
    const cm_ctx = makeMidTarsalOps(.cuneiform_med, k, fl, yan);
    const ci_ctx = makeMidTarsalOps(.cuneiform_int, k, fl, yan);
    const cl_ctx = makeMidTarsalOps(.cuneiform_lat, k, fl, yan);
    try bs.extractSdfBatch(mesh.gpa, mesh, &[_]bs.SdfBoxSpec(*const BoneOps28, bs.BoneFrame){
        .{ .bmin = Vec3.init(-0.16 * fl, yan * 0.24, -0.14 * fl), .bmax = Vec3.init(0.15 * fl, yan + 0.025 * k, 0.22 * fl), .nx = 26, .ny = 22, .nz = 28, .ctx = &tal_ctx, .xform_ctx = f_frame, .flip_winding = flip },
        .{ .bmin = Vec3.init(-0.18 * fl, 0.002 * k, -0.30 * fl), .bmax = Vec3.init(0.18 * fl, yan * 0.90, 0.18 * fl), .nx = 26, .ny = 24, .nz = 34, .ctx = &cal_ctx, .xform_ctx = f_frame, .flip_winding = flip },
        .{ .bmin = Vec3.init(-0.21 * fl, yan * 0.26, 0.12 * fl), .bmax = Vec3.init(0.08 * fl, yan * 0.92, 0.27 * fl), .nx = 18, .ny = 16, .nz = 16, .ctx = &nav_ctx, .xform_ctx = f_frame, .flip_winding = flip },
        .{ .bmin = Vec3.init(0.00 * fl, 0.004 * k, 0.11 * fl), .bmax = Vec3.init(0.22 * fl, yan * 0.74, 0.28 * fl), .nx = 18, .ny = 16, .nz = 18, .ctx = &cub_ctx, .xform_ctx = f_frame, .flip_winding = flip },
        .{ .bmin = Vec3.init(-0.21 * fl, yan * 0.24, 0.20 * fl), .bmax = Vec3.init(-0.03 * fl, yan * 0.92, 0.35 * fl), .nx = 16, .ny = 16, .nz = 16, .ctx = &cm_ctx, .xform_ctx = f_frame, .flip_winding = flip },
        .{ .bmin = Vec3.init(-0.10 * fl, yan * 0.30, 0.20 * fl), .bmax = Vec3.init(0.03 * fl, yan * 0.90, 0.32 * fl), .nx = 14, .ny = 14, .nz = 14, .ctx = &ci_ctx, .xform_ctx = f_frame, .flip_winding = flip },
        .{ .bmin = Vec3.init(-0.04 * fl, yan * 0.24, 0.20 * fl), .bmax = Vec3.init(0.10 * fl, yan * 0.84, 0.34 * fl), .nx = 14, .ny = 14, .nz = 14, .ctx = &cl_ctx, .xform_ctx = f_frame, .flip_winding = flip },
    }, BoneOps28.eval, bs.BoneFrame.map);
    const MtDef = struct { bx: f32, by: f32, bz: f32, hx: f32, hy: f32, hz: f32, arch: f32, hook: f32, r_base: f32, r_mid: f32, r_head: f32 };
    const mts = [5]MtDef{
        .{ .bx = -0.090 * fl, .by = yan * 0.56, .bz = 0.322 * fl, .hx = -0.098 * fl, .hy = 0.0182 * k, .hz = 0.516 * fl, .arch = 0.0064 * k, .hook = 0.0, .r_base = 0.0098 * k, .r_mid = 0.0066 * k, .r_head = 0.0098 * k },
        .{ .bx = -0.038 * fl, .by = yan * 0.58, .bz = 0.290 * fl, .hx = -0.036 * fl, .hy = 0.0154 * k, .hz = 0.536 * fl, .arch = 0.0066 * k, .hook = 0.0, .r_base = 0.0064 * k, .r_mid = 0.0038 * k, .r_head = 0.0064 * k },
        .{ .bx = 0.016 * fl, .by = yan * 0.50, .bz = 0.306 * fl, .hx = 0.020 * fl, .hy = 0.0146 * k, .hz = 0.508 * fl, .arch = 0.0054 * k, .hook = 0.0, .r_base = 0.0060 * k, .r_mid = 0.0036 * k, .r_head = 0.0060 * k },
        .{ .bx = 0.062 * fl, .by = yan * 0.40, .bz = 0.258 * fl, .hx = 0.072 * fl, .hy = 0.0138 * k, .hz = 0.468 * fl, .arch = 0.0042 * k, .hook = 0.0, .r_base = 0.0054 * k, .r_mid = 0.0033 * k, .r_head = 0.0055 * k },
        .{ .bx = 0.104 * fl, .by = yan * 0.34, .bz = 0.236 * fl, .hx = 0.118 * fl, .hy = 0.0130 * k, .hz = 0.422 * fl, .arch = 0.0030 * k, .hook = 0.0068 * fl, .r_base = 0.0046 * k, .r_mid = 0.0032 * k, .r_head = 0.0049 * k },
    };
    for (mts, 0..) |m, mi| {
        const bv_k: f32 = if (mi == 0) 1.15 else if (mi == 4) 1.04 else 1.12;
        try bs.addFrameRayTube(mesh, f_frame, Vec3.init(m.bx, m.by, m.bz), Vec3.init(m.hx, m.hy, m.hz), m.arch, m.hook, 12, 10, RayBoneCtx{ .r_base_u = m.r_base * rob, .r_base_v = m.r_base * rob * bv_k, .r_mid_u = m.r_mid * rob, .r_mid_v = m.r_mid * rob * 1.08, .r_head_u = m.r_head * rob, .r_head_v = m.r_head * rob * 1.04, .is_mt5_styloid = (mi == 4), .is_mt1_robust = (mi == 0), .side = side }, rayBoneProfile, .bone);
    }
    for ([2]f32{ -0.020 * fl, 0.020 * fl }) |sx_off| try bs.addFrameRayTube(mesh, f_frame, Vec3.init(-0.098 * fl + sx_off, 0.0086 * k, 0.494 * fl), Vec3.init(-0.098 * fl + sx_off, 0.0086 * k, 0.520 * fl), 0, 0, 4, 8, RayBoneCtx{ .r_base_u = 0.0035 * k * rob, .r_base_v = 0.0025 * k * rob, .r_mid_u = 0.0042 * k * rob, .r_mid_v = 0.0028 * k * rob, .r_head_u = 0.0035 * k * rob, .r_head_v = 0.0025 * k * rob }, rayBoneProfile, .bone);
    var toe_dist_anchors: [5]Vec3 = undefined;
    try bs.addFrameRayTube(mesh, f_frame, Vec3.init(-0.100 * fl, 0.0166 * k, 0.528 * fl), Vec3.init(-0.098 * fl, 0.0140 * k, 0.624 * fl), 0.0016 * k, 0, 8, 10, RayBoneCtx{ .r_base_u = 0.0084 * k * rob, .r_base_v = 0.0074 * k * rob, .r_mid_u = 0.0056 * k * rob, .r_mid_v = 0.0050 * k * rob, .r_head_u = 0.0076 * k * rob, .r_head_v = 0.0064 * k * rob }, rayBoneProfile, .bone);
    try bs.addFrameRayTube(mesh, f_frame, Vec3.init(-0.098 * fl, 0.0128 * k, (0.624 + 0.0058) * fl), Vec3.init(-0.096 * fl, 0.0108 * k, 0.712 * fl), 0.0005 * k, 0, 7, 10, RayBoneCtx{ .r_base_u = 0.0074 * k * rob, .r_base_v = 0.0060 * k * rob, .r_mid_u = 0.0052 * k * rob, .r_mid_v = 0.0044 * k * rob, .r_head_u = 0.0066 * k * rob, .r_head_v = 0.0045 * k * rob, .is_distal_tuft = true }, rayBoneProfile, .bone);
    toe_dist_anchors[0] = f_frame.toWorld(Vec3.init(-0.097 * fl, 0.0170 * k, 0.642 * fl));
    const ToeDef = struct { x0: f32, x1: f32, z_start: f32, lens: [3]f32, r_scale: f32 };
    const toes = [4]ToeDef{ .{ .x0 = -0.036 * fl, .x1 = -0.035 * fl, .z_start = 0.546 * fl, .lens = .{ 0.076 * fl, 0.043 * fl, 0.035 * fl }, .r_scale = 1.02 }, .{ .x0 = 0.020 * fl, .x1 = 0.018 * fl, .z_start = 0.518 * fl, .lens = .{ 0.072 * fl, 0.040 * fl, 0.033 * fl }, .r_scale = 0.96 }, .{ .x0 = 0.074 * fl, .x1 = 0.068 * fl, .z_start = 0.478 * fl, .lens = .{ 0.064 * fl, 0.036 * fl, 0.031 * fl }, .r_scale = 0.90 }, .{ .x0 = 0.122 * fl, .x1 = 0.111 * fl, .z_start = 0.432 * fl, .lens = .{ 0.052 * fl, 0.030 * fl, 0.028 * fl }, .r_scale = 0.84 } };
    const PhalSpec = struct { x0_t: f32, x1_t: f32, y0: f32, y1: f32, arch: f32, n: usize, r: [6]f32, tuft: bool };
    const ph_specs = [3]PhalSpec{ .{ .x0_t = 0.0, .x1_t = 0.48, .y0 = 0.0144, .y1 = 0.0148, .arch = 0.0016, .n = 7, .r = .{ 0.0052, 0.0048, 0.0033, 0.0031, 0.0046, 0.0042 }, .tuft = false }, .{ .x0_t = 0.48, .x1_t = 0.80, .y0 = 0.0144, .y1 = 0.0120, .arch = 0.0007, .n = 6, .r = .{ 0.0044, 0.0040, 0.0032, 0.0030, 0.0042, 0.0038 }, .tuft = false }, .{ .x0_t = 0.80, .x1_t = 1.0, .y0 = 0.0114, .y1 = 0.0096, .arch = 0.0003, .n = 6, .r = .{ 0.0040, 0.0036, 0.0031, 0.0028, 0.0038, 0.0030 }, .tuft = true } };
    for (toes, 0..) |td, ti| {
        const s = td.r_scale * k * rob;
        var z_cur = td.z_start;
        for (ph_specs, 0..) |ps_it, pi| {
            const z_end = z_cur + td.lens[pi];
            if (pi == 2) toe_dist_anchors[ti + 1] = f_frame.toWorld(Vec3.init(lerp(td.x0, td.x1, ps_it.x0_t), 0.0144 * k, z_cur + 0.006 * fl));
            try bs.addFrameRayTube(mesh, f_frame, Vec3.init(lerp(td.x0, td.x1, ps_it.x0_t), ps_it.y0 * k, z_cur), Vec3.init(lerp(td.x0, td.x1, ps_it.x1_t), ps_it.y1 * k, z_end), ps_it.arch * k, 0, ps_it.n, 10, RayBoneCtx{ .r_base_u = ps_it.r[0] * s, .r_base_v = ps_it.r[1] * s, .r_mid_u = ps_it.r[2] * s, .r_mid_v = ps_it.r[3] * s, .r_head_u = ps_it.r[4] * s, .r_head_v = ps_it.r[5] * s, .is_distal_tuft = ps_it.tuft }, rayBoneProfile, .bone);
            z_cur = z_end + 0.0052 * fl;
        }
    }
    if (anchors) |anc| {
        const si = ba.sideIdx(side);
        bs.applyFrameAnchors(f_frame, &.{ .{ .dst = &anc.calcaneal_tub[si], .lp = Vec3.init(0.002 * fl, yan * 0.50, -0.228 * fl) }, .{ .dst = &anc.calcaneal_med_proc[si], .lp = Vec3.init(-heel_w * 0.56, 0.0152 * k, -0.160 * fl) }, .{ .dst = &anc.calcaneal_lat_proc[si], .lp = Vec3.init(heel_w * 0.60, 0.0156 * k, -0.156 * fl) }, .{ .dst = &anc.sustentaculum_inf[si], .lp = Vec3.init(-0.062 * fl, yan * 0.42, 0.016 * fl) }, .{ .dst = &anc.sinus_tarsi[si], .lp = Vec3.init(0.044 * fl, yan * 0.58, 0.074 * fl) }, .{ .dst = &anc.navicular_arch[si], .lp = Vec3.init(-0.100 * fl, yan * 0.52, 0.194 * fl) }, .{ .dst = &anc.cuneiform1_med[si], .lp = Vec3.init(-0.098 * fl, yan * 0.48, 0.278 * fl) }, .{ .dst = &anc.mt1_base_plantar[si], .lp = Vec3.init(-0.088 * fl, yan * 0.39, 0.326 * fl) }, .{ .dst = &anc.metatarsal5_base[si], .lp = Vec3.init(0.114 * fl, yan * 0.34, 0.236 * fl) }, .{ .dst = &anc.dorsal_foot_mid[si], .lp = Vec3.init(0.004 * fl, yan * 0.58, 0.348 * fl) }, .{ .dst = &anc.ankle_ant[si], .lp = Vec3.init(-0.004 * fl, yan * 0.88, 0.066 * fl) }, .{ .dst = &anc.toe_prox_med_hallux[si], .lp = Vec3.init(-0.114 * fl, 0.0165 * k, 0.542 * fl) }, .{ .dst = &anc.toe_prox_lat_minimi[si], .lp = Vec3.init(0.130 * fl, 0.0135 * k, 0.440 * fl) }, .{ .dst = &anc.hallux_distal_plantar[si], .lp = Vec3.init(-0.097 * fl, 0.0088 * k, 0.648 * fl) } });
        for (mts, 0..) |m, mi| {
            anc.mt_base_dorsal[si][mi] = f_frame.toWorld(Vec3.init(m.bx, m.by + m.r_base * 0.95, m.bz + 0.012 * fl));
            anc.mt_head_dorsal[si][mi] = f_frame.toWorld(Vec3.init(m.hx, m.hy + m.r_head * 0.95, m.hz - 0.006 * fl));
            anc.mt_head_plantar[si][mi] = f_frame.toWorld(Vec3.init(m.hx, @max(m.hy - m.r_head * 0.95, 0.0075 * k), m.hz - 0.008 * fl));
            anc.toe_distal_dorsal[si][mi] = toe_dist_anchors[mi];
        }
    }
}

pub fn build(mesh: *QuadMesh, scene: *AnatomyScene, atlas: *const LandmarkAtlas, anchors: ?*ba.OsteoAnchors) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const rob = (1.0 + 0.08 * sp.sex - 0.08 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const kw = sp.knee_r * 0.72 * std.math.clamp(sp.bone_params.joint_flare, 0.75, 1.40);
    const j = atlas.bind_joints;
    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const b_th: Bone = if (side > 0) .thigh_l else .thigh_r;
        const b_sh: Bone = if (side > 0) .shin_l else .shin_r;
        const b_ft: Bone = if (side > 0) .foot_l else .foot_r;
        const flip = side < 0.0;
        const hip_b = j[@backingInt(b_th)];
        const kn_b = j[@backingInt(b_sh)];
        const an_b = j[@backingInt(b_ft)];
        const troch_b = atlas.lmBind(.greater_troch, side);
        const pat_b = atlas.lmBind(.patella, side);
        const tub_b = atlas.lmBind(.tibial_tub, side);
        const v_leg_start = mesh.verts.items.len;
        {
            const shaft_top_b = Vec3.init(hip_b.x + side * ((troch_b.x - hip_b.x) * side * lerp(0.81, 0.73, sp.sex)), hip_b.y - lerp(0.041, 0.034, sp.sex) * k, hip_b.z - 0.0095 * k);
            const knee_mid_b = kn_b.add(Vec3.init(0, 0.015 * k, -0.002 * k));
            const femur_axis = shaft_top_b.sub(knee_mid_b);
            const femur_len = bs.vecLen(femur_axis);
            const f_frame = bs.BoneFrame.fromUpHint(atlas, b_th, knee_mid_b, femur_axis, Vec3.init(0, 0, 1), side);
            const head_r = (0.0226 + 0.0018 * sp.sex) * k * (1.0 - 0.14 * sp.stylize_anime) * 0.915;
            const p_hip_l = f_frame.bindToLocal(hip_b);
            const p_head_l = f_frame.bindToLocal(hip_b.add(Vec3.init(side * 0.766, -0.588, 0.258).norm().mul(0.0015 * k)));
            const p_troch_l = f_frame.bindToLocal(troch_b.add(Vec3.init(-side * 0.0030 * k, -0.0020 * k, -0.0052 * k)));
            const p_kn_l = f_frame.bindToLocal(kn_b);
            const w_lat = f_frame.bindDirToLocal(Vec3.init(side, 0, 0));
            const w_up = f_frame.bindDirToLocal(Vec3.init(0, 1, 0));
            const w_ant = f_frame.bindDirToLocal(Vec3.init(0, 0, 1));
            const f_ctx = makeFemurCtx(k, rob, sp.sex, head_r, kw, sp.knee_r, femur_len, p_head_l, p_troch_l, p_kn_l, w_lat, w_up, w_ant);
            try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(@min(p_head_l.x - head_r - 0.010 * k, -kw * 1.28), -0.042 * k, -0.054 * k), Vec3.init(@max(p_troch_l.x + 0.036 * k, kw * 1.28), @max(p_head_l.y + head_r, p_troch_l.y + 0.028 * k) + 0.010 * k, @max(sp.knee_r * 0.72, 0.044 * k)), 36, 84, 30, &f_ctx, evalFemur, f_frame, bs.BoneFrame.map, 2, flip, .bone);
            if (anchors) |anc| {
                bs.applyFrameAnchors(f_frame, &.{ .{ .dst = &anc.fem_head[si], .lp = p_hip_l }, .{ .dst = &anc.greater_troch[si], .lp = p_troch_l.add(Vec3.init(0.011 * k * rob, -0.008 * k, -0.002 * k)) }, .{ .dst = &anc.lesser_troch[si], .lp = Vec3.init(-0.0148 * k * rob, femur_len - 0.036 * k, -0.0128 * k) }, .{ .dst = &anc.gluteal_tub[si], .lp = Vec3.init(0.004 * k, femur_len - 0.072 * k, -0.012 * k) }, .{ .dst = &anc.fem_med_condyle[si], .lp = p_kn_l.add(w_lat.mul(-kw * 0.54)).add(w_up.mul(0.022 * k)).add(w_ant.mul(-0.032 * k)) }, .{ .dst = &anc.fem_lat_condyle[si], .lp = p_kn_l.add(w_lat.mul(kw * 0.55)).add(w_up.mul(0.022 * k)).add(w_ant.mul(-0.030 * k)) }, .{ .dst = &anc.fem_med_epi[si], .lp = p_kn_l.add(w_lat.mul(-kw * 0.98)).add(w_up.mul(0.0195 * k)).add(w_ant.mul(-0.0040 * k)) }, .{ .dst = &anc.fem_lat_epi[si], .lp = p_kn_l.add(w_lat.mul(kw * 0.95)).add(w_up.mul(0.0195 * k)).add(w_ant.mul(-0.0042 * k)) } });
                const y_sh0 = 0.016 * k;
                const y_sh1 = femur_len - 0.014 * k;
                for (0..6) |fi| {
                    const ts = 0.88 - 0.70 * (@as(f32, @floatFromInt(fi)) / 5.0);
                    const scx = (-0.0015 * k) * @sin(ts * std.math.pi) + (0.0036 * k) * bs.smoothstep(0.76, 1.0, ts);
                    const scz = (-0.0018 * k) * (1.0 - ts) + (-0.0015 * k) * ts + (0.0166 * k) * @sin(std.math.pow(f32, ts, 0.86) * std.math.pi);
                    const py = lerp(y_sh0, y_sh1, ts);
                    anc.fem_shaft[si][fi] = f_frame.toWorld(Vec3.init(scx, py, scz + 0.012 * k * rob));
                    anc.linea_aspera[si][fi] = f_frame.toWorld(Vec3.init(scx, py, scz - 0.016 * k * rob));
                }
            }
        }
        {
            const p_frame = bs.BoneFrame.fromUpHint(atlas, b_sh, kn_b.add(Vec3.init(side * 0.0010 * k, 0.0180 * k, sp.knee_r * 0.620)), Vec3.init(0, 1, 0), Vec3.init(0, 0, 1), side);
            const pw = sp.knee_r * 0.465;
            const ph = sp.knee_r * 0.485;
            const pt = sp.knee_r * 0.220;
            const p_ctx = makePatellaOps(pw, ph, pt);
            try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-pw * 1.28, -ph * 1.28, -pt * 1.38), Vec3.init(pw * 1.28, ph * 1.28, pt * 1.38), 20, 20, 16, &p_ctx, evalPatellaSdf, p_frame, bs.BoneFrame.map, 2, flip, .bone);
            if (anchors) |anc| bs.applyFrameAnchors(p_frame, &.{ .{ .dst = &anc.patella_center[si], .lp = Vec3.init(0, 0, pt * 0.86) }, .{ .dst = &anc.patella_sup[si], .lp = Vec3.init(0, ph * 0.84, pt * 0.40) }, .{ .dst = &anc.patella_inf[si], .lp = Vec3.init(0, -ph * 0.80, pt * 0.35) }, .{ .dst = &anc.patella_med[si], .lp = Vec3.init(-pw * 0.94, 0.002 * k, pt * 0.35) }, .{ .dst = &anc.patella_lat[si], .lp = Vec3.init(pw * 0.94, 0.002 * k, pt * 0.35) } });
        }
        {
            const shin_axis = kn_b.sub(an_b);
            const shin_len = bs.vecLen(shin_axis);
            const t_frame = bs.BoneFrame.fromUpHint(atlas, b_sh, an_b, shin_axis, Vec3.init(0, 0, 1), side);
            const p_tub = t_frame.bindToLocal(tub_b);
            const t_ctx = makeTibiaCtx(k, rob, shin_len, kw, sp.knee_r, sp.ankle_rx, sp.ankle_rz, p_tub);
            const bound_x = @max(kw * 1.38, sp.ankle_rx * 1.26);
            try bs.extractSdfMesh(mesh.gpa, mesh, Vec3.init(-bound_x, -0.015 * k, -0.048 * k), Vec3.init(bound_x, shin_len + 0.008 * k, @max(sp.knee_r * 0.78, 0.046 * k)), 34, 86, 30, &t_ctx, evalTibia, t_frame, bs.BoneFrame.map, 2, flip, .bone);
            if (anchors) |anc| {
                const y_plat = shin_len - 0.0092 * k;
                bs.applyFrameAnchors(t_frame, &.{ .{ .dst = &anc.tibial_tub[si], .lp = Vec3.init(0.0020 * k, y_plat - 0.042 * k, @max(p_tub.z * 0.76, sp.knee_r * 0.45) + 0.008 * k) }, .{ .dst = &anc.gerdy_tub[si], .lp = Vec3.init(kw * 0.90, y_plat - 0.0165 * k, 0.0145 * k) }, .{ .dst = &anc.pes_anserinus[si], .lp = Vec3.init(-kw * 0.64, y_plat - 0.048 * k, 0.008 * k) }, .{ .dst = &anc.tibial_med_condyle_post[si], .lp = Vec3.init(-kw * 0.64, y_plat - 0.015 * k, -0.025 * k) }, .{ .dst = &anc.med_malleolus[si], .lp = Vec3.init(-sp.ankle_rx * 0.72, -0.0024 * k, 0.0074 * k) }, .{ .dst = &anc.malleolar_sulcus_med[si], .lp = Vec3.init(-sp.ankle_rx * 0.74, 0.0020 * k, -0.0076 * k) }, .{ .dst = &anc.soleal_line[si][0], .lp = Vec3.init(kw * 0.48, y_plat - 0.036 * k, -0.016 * k) }, .{ .dst = &anc.soleal_line[si][1], .lp = Vec3.init(0.0045 * k, y_plat - 0.078 * k, -0.015 * k) }, .{ .dst = &anc.soleal_line[si][2], .lp = Vec3.init(-0.0095 * k * rob, y_plat - 0.126 * k, -0.012 * k) } });
                const y0 = 0.024 * k;
                const y1 = y_plat - 0.028 * k;
                bs.writeFrameLine(&anc.tibia_crest[si], t_frame, Vec3.init(0.002 * k, lerp(y0, y1, 0.90), 0.018 * k * rob), Vec3.init(0.002 * k, lerp(y0, y1, 0.12), 0.018 * k * rob));
                bs.writeFrameLine(&anc.tibia_lat_face[si], t_frame, Vec3.init(0.014 * k * rob, lerp(y0, y1, 0.90), 0.005 * k * rob), Vec3.init(0.014 * k * rob, lerp(y0, y1, 0.12), 0.005 * k * rob));
            }
        }
        {
            const p_apex = kn_b.add(Vec3.init(side * kw * 0.89, -0.0215 * k, -0.0168 * k));
            const p_head = kn_b.add(Vec3.init(side * kw * 0.94, -0.0335 * k, -0.0148 * k));
            const p_neck = kn_b.add(Vec3.init(side * kw * 0.90, -0.059 * k, -0.0135 * k));
            const p_synd = an_b.add(Vec3.init(side * sp.ankle_rx * 0.745, 0.026 * k, -0.0068 * k));
            const p_boss = an_b.add(Vec3.init(side * sp.ankle_rx * 0.825, -0.0010 * k, -0.0098 * k));
            const p_lmal = an_b.add(Vec3.init(side * sp.ankle_rx * 0.775, -0.0145 * k, -0.0128 * k));
            var f_pts: [36]Vec3 = undefined;
            for (0..36) |idx| {
                const t = @as(f32, @floatFromInt(idx)) / 35.0;
                const bp = if (t < 0.05) lerpV(p_apex, p_head, t / 0.05) else if (t < 0.13) lerpV(p_head, p_neck, (t - 0.05) / 0.08) else if (t < 0.85) blk: {
                    const u = (t - 0.13) / 0.72;
                    const su = @sin(u * std.math.pi);
                    break :blk lerpV(p_neck, p_synd, u).add(Vec3.init(side * 0.0026 * k * su, 0.0, -0.0022 * k * su));
                } else if (t < 0.93) lerpV(p_synd, p_boss, (t - 0.85) / 0.08) else lerpV(p_boss, p_lmal, (t - 0.93) / 0.07);
                f_pts[idx] = atlas.pt(b_sh, bp);
            }
            try bs.addSculptedTube(mesh, &f_pts, Vec3.init(0, 0, 1), 16, FibulaProfileCtx{ .k = k, .rob = rob, .side = side }, fibulaProfile, .bone);
            if (anchors) |anc| {
                anc.fibular_head[si] = atlas.pt(b_sh, p_head);
                anc.lat_malleolus[si] = atlas.pt(b_sh, p_lmal);
                anc.retromalleolar_lat[si] = atlas.pt(b_sh, p_lmal.add(Vec3.init(-side * 0.0015 * k, 0.0045 * k, -0.0080 * k)));
                for (0..5) |fi| anc.fibula_shaft[si][fi] = f_pts[2 + (fi * 32) / 4];
            }
        }
        bs.stampPart(mesh, v_leg_start, if (side > 0) .leg_l else .leg_r);
        const v_foot_start = mesh.verts.items.len;
        try buildFoot26(mesh, atlas, b_ft, side, k, rob, anchors);
        bs.stampPart(mesh, v_foot_start, if (side > 0) .foot_l else .foot_r);
        const fl = sp.foot_len;
        const fwd = Vec3.init(0, 0, 1);
        const up = Vec3.init(0, 1, 0);
        const mid_f_b = lerpV(troch_b.add(Vec3.init(-side * 0.012 * k, -0.036 * k, -0.005 * k)), kn_b.add(Vec3.init(0, 0.015 * k, 0)), 0.5).add(Vec3.init(0, 0, 0.014 * k));
        try bs.addBoneProxies(scene, &.{ bs.proxy("b_femur_neck", .{ atlas.pt(b_th, hip_b), atlas.pt(b_th, troch_b) }, .{ 0.020 * k, 0.019 * k }, .{ 0.020 * k, 0.019 * k }, fwd), bs.proxy("b_femur_shaft", .{ atlas.pt(b_th, troch_b.add(Vec3.init(-side * 0.003 * k, -0.002 * k, -0.005 * k))), atlas.pt(b_th, mid_f_b), atlas.pt(b_th, kn_b.add(Vec3.init(0, 0.014 * k, -0.004 * k))) }, .{ 0.020 * k, 0.014 * k, kw * 0.95 }, .{ 0.018 * k, 0.014 * k, 0.026 * k }, fwd), bs.proxy("b_patella", .{ atlas.pt(b_sh, pat_b.add(Vec3.init(0, 0.020 * k, 0))), atlas.pt(b_sh, pat_b.add(Vec3.init(0, -0.008 * k, 0))) }, .{ sp.knee_r * 0.42, sp.knee_r * 0.30 }, .{ sp.knee_r * 0.19, sp.knee_r * 0.16 }, fwd), bs.proxy("b_tibia", .{ atlas.pt(b_sh, kn_b.add(Vec3.init(0, -0.020 * k, -0.004 * k))), atlas.pt(b_sh, tub_b.add(Vec3.init(0, 0, -0.006 * k))), atlas.pt(b_sh, lerpV(kn_b, an_b, 0.58)), atlas.pt(b_sh, an_b.add(Vec3.init(-side * sp.ankle_rx * 0.15, 0.012 * k, 0))) }, .{ kw * 0.96, 0.018 * k, 0.013 * k, sp.ankle_rx * 0.76 }, .{ 0.026 * k, 0.022 * k, 0.016 * k, sp.ankle_rz * 0.54 }, fwd), bs.proxy("b_fibula", .{ atlas.pt(b_sh, kn_b.add(Vec3.init(side * kw * 0.94, -0.034 * k, -0.015 * k))), atlas.pt(b_sh, lerpV(kn_b, an_b, 0.50).add(Vec3.init(side * kw * 0.86, 0, -0.011 * k))), atlas.pt(b_sh, an_b.add(Vec3.init(side * sp.ankle_rx * 0.80, -0.010 * k, -0.011 * k))) }, .{ 0.011 * k, 0.006 * k, 0.010 * k }, .{ 0.011 * k, 0.006 * k, 0.010 * k }, fwd), bs.proxy("b_talus_calcaneus", .{ atlas.pt(b_ft, Vec3.init(an_b.x, 0.024 * k, an_b.z - 0.23 * fl)), atlas.pt(b_ft, Vec3.init(an_b.x, sp.y_ankle * 0.78, an_b.z)), atlas.pt(b_ft, Vec3.init(an_b.x, 0.030 * k, an_b.z + 0.22 * fl)) }, .{ sp.ankle_rx * 0.55, sp.ankle_rx * 0.65, fl * 0.14 }, .{ 0.018 * k, 0.026 * k, 0.018 * k }, up) });
        for ([3]f32{ -0.115 * fl, -0.010 * fl, 0.115 * fl }, [3]f32{ 0.725 * fl, 0.730 * fl, 0.585 * fl }, [3]f32{ 0.012 * k, 0.018 * k, 0.012 * k }) |rxs, rzs, rru| {
            const rx = side * rxs;
            const r_u = [_]f32{ rru, rru, rru * 0.75 };
            const r_v = [_]f32{ 0.013 * k, 0.010 * k, 0.007 * k };
            try bs.addBoneProxy(scene, "b_foot_ray", &.{ atlas.pt(b_ft, Vec3.init(an_b.x + rx * 0.85, 0.028 * k, an_b.z + 0.25 * fl)), atlas.pt(b_ft, Vec3.init(an_b.x + rx, 0.016 * k, an_b.z + 0.55 * fl)), atlas.pt(b_ft, Vec3.init(an_b.x + rx, 0.010 * k, an_b.z + rzs)) }, &r_u, &r_v, up);
        }
    }
}
