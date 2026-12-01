//! Layer 4 (L4): Anatomical Superficial Venous Network (`tissues/veins.zig`).
//!
//! Generates a high-density, smoothly meandering, anatomically branching superficial venous tree
//! conforming cleanly to the upgraded L1 osteology & L2 myology fascia across Male / Female / Anime presets:
//!   - Head & Neck: External Jugular (gracefully crossing SCM surface to supraclavicular fossa),
//!     Posterior Auricular tributary, Anterior Jugular (flush on Sternohyoid), Superficial Temporal
//!     (trunk crossing zygomatic root + meandering Frontal & Parietal branches), and Facial vein.
//!   - Upper Limb & Hand: Complete Cephalic (deltopectoral groove -> lateral biceps -> radial forearm),
//!     Accessory Cephalic, Basilic (basilic hiatus -> medial biceps -> ulnar forearm), oblique Median Cubital
//!     & Median Antebrachial forming the classic M/H cubital plexus, plus a 27-bone-synced Dorsal Venous
//!     Network of the Hand (interweaving Y/W dorsal arch + dorsal metacarpal & thumb tributaries).
//!   - Lower Limb & Foot: Complete Great Saphenous (medial foot -> anterior medial malleolus -> posteromedial
//!     knee -> anteromedial thigh -> saphenous opening) + anterior leg arch & anterior accessory saphenous
//!     tributaries, Small Saphenous (lateral foot -> posterior lateral malleolus -> concave Achilles ->
//!     sural groove between gastrocnemius heads -> popliteal fossa) + Giacomini communicating branch,
//!     and Dorsal Venous Arch of the Foot with dorsal metatarsal tributaries.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const sys = @import("../system.zig");
const ba = @import("../anchors.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;
const LandmarkAtlas = ansur.LandmarkAtlas;
const AnatomyScene = sys.AnatomyScene;

inline fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0.0, 1.0);
}

inline fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

inline fn lerpV(a: Vec3, b: Vec3, t: f32) Vec3 {
    return a.mul(1.0 - t).add(b.mul(t));
}

inline fn vecLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

inline fn safeNorm(v: Vec3, fb: Vec3) Vec3 {
    const l2 = v.dot(v);
    return if (l2 > 1e-12) v.mul(1.0 / @sqrt(l2)) else fb;
}

inline fn clampMedial(p: Vec3, side: f32, min_abs_x: f32) Vec3 {
    var out = p;
    if (side * out.x < min_abs_x) {
        out.x = side * min_abs_x;
    }
    return out;
}

/// Evaluates a centripetal Catmull-Rom spline (alpha = 0.5) over `pts` at global parameter `u in [0, 1]`.
/// Zero sharp corners, zero loop/overshoot at uneven control spacing!
fn evalCentripetalCatmull(pts: []const Vec3, u_in: f32) Vec3 {
    const n = pts.len;
    if (n == 0) return .{};
    if (n == 1) return pts[0];
    if (n == 2) return lerpV(pts[0], pts[1], clamp01(u_in));

    var cum: [32]f32 = undefined;
    const m = @min(n, cum.len);
    cum[0] = 0.0;
    for (1..m) |i| {
        const d = @max(vecLen(pts[i].sub(pts[i - 1])), 1e-5);
        cum[i] = cum[i - 1] + d;
    }
    const total = @max(cum[m - 1], 1e-5);
    const target = clamp01(u_in) * total;

    var seg: usize = 0;
    while (seg + 1 < m - 1 and cum[seg + 1] < target) : (seg += 1) {}
    const seg_len = @max(cum[seg + 1] - cum[seg], 1e-5);
    const local_t = clamp01((target - cum[seg]) / seg_len);

    const p1 = pts[seg];
    const p2 = pts[seg + 1];
    const p0 = if (seg > 0) pts[seg - 1] else p1.mul(2.0).sub(p2);
    const p3 = if (seg + 2 < m) pts[seg + 2] else p2.mul(2.0).sub(p1);

    const d01 = @max(@sqrt(vecLen(p1.sub(p0))), 1e-4);
    const d12 = @max(@sqrt(vecLen(p2.sub(p1))), 1e-4);
    const d23 = @max(@sqrt(vecLen(p3.sub(p2))), 1e-4);

    const t0: f32 = 0.0;
    const t1: f32 = d01;
    const t2: f32 = t1 + d12;
    const t3: f32 = t2 + d23;
    const t = lerp(t1, t2, local_t);

    const a1 = p0.mul((t1 - t) / (t1 - t0)).add(p1.mul((t - t0) / (t1 - t0)));
    const a2 = p1.mul((t2 - t) / (t2 - t1)).add(p2.mul((t - t1) / (t2 - t1)));
    const a3 = p2.mul((t3 - t) / (t3 - t2)).add(p3.mul((t - t2) / (t3 - t2)));

    const b1 = a1.mul((t2 - t) / (t2 - t0)).add(a2.mul((t - t0) / (t2 - t0)));
    const b2 = a2.mul((t3 - t) / (t3 - t1)).add(a3.mul((t - t1) / (t3 - t1)));

    return b1.mul((t2 - t) / (t2 - t1)).add(b2.mul((t - t1) / (t2 - t1)));
}

/// Evaluates smoothly interpolated outward normal hint along control points.
fn evalNormalPolyline(nrms: []const Vec3, u_in: f32) Vec3 {
    const n = nrms.len;
    if (n == 0) return Vec3.init(0, 0, 1);
    if (n == 1) return safeNorm(nrms[0], Vec3.init(0, 0, 1));
    const f = clamp01(u_in) * @as(f32, @floatFromInt(n - 1));
    const i: usize = @min(@as(usize, @intFromFloat(@floor(f))), n - 2);
    const t = f - @as(f32, @floatFromInt(i));
    return safeNorm(lerpV(nrms[i], nrms[i + 1], t), Vec3.init(0, 0, 1));
}

const VeinSpec = struct {
    name: []const u8,
    ctrl: []const Vec3,
    normals: []const Vec3,
    r_start: f32,
    r_end: f32,
    n_samples: usize = 20,
    meander_amp: f32 = 0.0,
    meander_freq: f32 = 2.2,
    phase: f32 = 0.0,
    start_taper: f32 = 1.0,
    end_taper: f32 = 1.0,
    part_mask: u16,
    snap_lift_mm: f32 = 1.05,
};

/// Emits a densely sampled, organically meandering superficial vein by resampling via centripetal Catmull-Rom,
/// applying tangent-plane harmonic meander (pinned to 0 at junctions), optionally snapping to L2 fascia BVH,
/// and seamlessly chaining `MAX_STATIONS`-sized smooth `AnatStrand` segments (`radial_segs = 8`).
fn emitSmoothVein(
    scene: *AnatomyScene,
    surface: ?*const ba.TissueSurfaceSnapper,
    vs: VeinSpec,
) !void {
    if (vs.ctrl.len < 2) return;
    const max_pts: usize = 45;
    const n = std.math.clamp(vs.n_samples, 6, max_pts);

    var pts: [max_pts]Vec3 = undefined;
    var nrms: [max_pts]Vec3 = undefined;
    var rads: [max_pts]f32 = undefined;

    for (0..n) |i| {
        const u = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        pts[i] = evalCentripetalCatmull(vs.ctrl, u);
        nrms[i] = evalNormalPolyline(vs.normals, u);

        var r = lerp(vs.r_start, vs.r_end, u);
        if (vs.start_taper < 0.999 and u < 0.14) {
            const st = u / 0.14;
            r *= lerp(vs.start_taper, 1.0, st * st * (3.0 - 2.0 * st));
        }
        if (vs.end_taper < 0.999 and u > 0.86) {
            const et = (1.0 - u) / 0.14;
            r *= lerp(vs.end_taper, 1.0, et * et * (3.0 - 2.0 * et));
        }
        rads[i] = @max(r, 0.00052);
    }

    if (@abs(vs.meander_amp) > 1e-6) {
        var orig: [max_pts]Vec3 = undefined;
        @memcpy(orig[0..n], pts[0..n]);
        for (1..n - 1) |i| {
            const u = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
            const tan = safeNorm(orig[i + 1].sub(orig[i - 1]), Vec3.init(0, 1, 0));
            const sn = nrms[i];
            const binorm = safeNorm(tan.cross(sn), Vec3.init(1, 0, 0));
            const env = @sin(u * std.math.pi);
            const env2 = env * (0.45 + 0.55 * env);
            const w1 = @sin(u * vs.meander_freq * std.math.tau + vs.phase);
            const w2 = @sin(u * (vs.meander_freq * 1.71) * std.math.tau + vs.phase * 1.618 + 0.75);
            const disp = vs.meander_amp * env2 * (0.70 * w1 + 0.30 * w2);
            pts[i] = orig[i].add(binorm.mul(disp));
        }
    }

    // Optional exact L2 muscle / L1 bone outer-fascia BVH snapping when TissueSurfaceSnapper is provided
    if (surface) |snapper| {
        for (0..n) |i| {
            const lift_mm = vs.snap_lift_mm + rads[i] * 520.0;
            const res = snapper.snapToOuterSurface(pts[i], vs.part_mask, lift_mm, nrms[i]);
            if (res.found and res.shift_mm < 26.0) {
                pts[i] = res.lifted_pos;
                nrms[i] = res.normal;
            }
        }
        var prev = pts[0];
        for (1..n - 1) |i| {
            const cur = pts[i];
            const avg = prev.add(pts[i + 1]).mul(0.5);
            pts[i] = cur.mul(0.74).add(avg.mul(0.26));
            prev = cur;
        }
    }

    const max_st = sys.MAX_STATIONS;
    var start: usize = 0;
    while (start + 1 < n) {
        const end_idx = @min(start + max_st - 1, n - 1);
        const count = end_idx - start + 1;
        var st: sys.AnatStrand = .{
            .name = vs.name,
            .layer = .vessel,
            .n_pts = count,
            .pts = undefined,
            .ru = undefined,
            .rv = undefined,
            .up_hint = nrms[start + count / 2],
            .radial_segs = 8,
            .skin_blend = 0.0018,
            .supports_skin = false,
            .visible = true,
            .part_mask = vs.part_mask,
        };
        for (0..count) |j| {
            st.pts[j] = pts[start + j];
            const r = rads[start + j];
            st.ru[j] = r * 1.05;
            st.rv[j] = r * 0.88;
        }
        try scene.addStrand(st);
        if (end_idx == n - 1) break;
        start = end_idx;
    }
}

/// Evaluates an exact point along a trunk's centripetal spline (including its tangent-plane meander!)
/// so every Y / M / H branch junction connects with sub-millimeter watertight precision!
fn evalTrunkMeanderPoint(
    ctrl: []const Vec3,
    normals: []const Vec3,
    meander_amp: f32,
    meander_freq: f32,
    phase: f32,
    u_in: f32,
) Vec3 {
    const u = clamp01(u_in);
    const p = evalCentripetalCatmull(ctrl, u);
    if (@abs(meander_amp) <= 1e-6 or u <= 0.001 or u >= 0.999) return p;
    const eps: f32 = 0.01;
    const p0 = evalCentripetalCatmull(ctrl, @max(0.0, u - eps));
    const p1 = evalCentripetalCatmull(ctrl, @min(1.0, u + eps));
    const tan = safeNorm(p1.sub(p0), Vec3.init(0, 1, 0));
    const sn = evalNormalPolyline(normals, u);
    const binorm = safeNorm(tan.cross(sn), Vec3.init(1, 0, 0));
    const env = @sin(u * std.math.pi);
    const env2 = env * (0.45 + 0.55 * env);
    const w1 = @sin(u * meander_freq * std.math.tau + phase);
    const w2 = @sin(u * (meander_freq * 1.71) * std.math.tau + phase * 1.618 + 0.75);
    return p.add(binorm.mul(meander_amp * env2 * (0.70 * w1 + 0.30 * w2)));
}

/// Exact 27-bone dorsal hand & wrist frame mirror of L1 `bones/arm.zig` & L2 `muscles/arm.zig`.
const HandVeinRig = struct {
    h_dist: Vec3,
    h_dors: Vec3,
    h_palm: Vec3,
    h_rad: Vec3,
    h_uln: Vec3,
    hsl: f32,
    hw: f32,
    br: f32,
    comp1: Vec3,
    comp2: Vec3,
    comp4: Vec3,
    ulna_head_dors: Vec3,
    carpal_dors_arch: Vec3,
    th_base: Vec3,
    th_mc_mid: Vec3,
    th_mcp: Vec3,
    th_dors: Vec3,
    mc_base: [4]Vec3,
    mc_mid: [4]Vec3,
    mc_head: [4]Vec3,
    mc_dors: [4]Vec3,
    r_mc: [4]f32,
};

fn buildHandVeinRig(atlas: *const LandmarkAtlas, side: f32) HandVeinRig {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const br = k * (1.0 + 0.12 * sp.sex) * (1.0 - 0.10 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
    const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
    const b_hd: Bone = if (side > 0) .hand_l else .hand_r;

    const sh = atlas.bind_joints[@intFromEnum(b_ua)];
    const el = atlas.bind_joints[@intFromEnum(b_fa)];
    const wr = atlas.bind_joints[@intFromEnum(b_hd)];

    const p_hum_prox = sh.add(Vec3.init(-side * (0.002 + 0.005 * sp.stylize_anime) * k, (-0.012 + 0.008 * sp.stylize_anime) * k, -0.002 * k));
    const h_vec = el.sub(p_hum_prox);
    const h_len = @max(vecLen(h_vec), 0.12);
    const hy = h_vec.mul(1.0 / h_len);
    const hz = safeNorm(Vec3.init(0, 0, 1).sub(hy.mul(hy.z)), Vec3.init(0, 0, 1));
    const hx = safeNorm(hz.cross(hy).mul(side), Vec3.init(side, 0, 0));

    const f_vec = wr.sub(el);
    const f_len = @max(vecLen(f_vec), 0.12);
    const fy = f_vec.mul(1.0 / f_len);
    const fz = safeNorm(Vec3.init(0, 0, 1).sub(fy.mul(fy.z)), Vec3.init(0, 0, 1));
    const fx = safeNorm(fz.cross(fy).mul(side), Vec3.init(side, 0, 0));

    const rad_prox_b = el.add(hx.mul(0.0115 * br)).add(hy.mul(0.0116 * k)).add(hz.mul(0.0056 * br));
    const rad_dist_b = wr.add(fx.mul(0.0004 * br)).add(fy.mul(-0.0018 * k)).add(fz.mul(0.0068 * br));
    const r_vec = rad_dist_b.sub(rad_prox_b);
    const r_len = @max(vecLen(r_vec), 0.12);
    const r_uy = r_vec.mul(1.0 / r_len);
    const r_uz = safeNorm(Vec3.init(0, 0, 1).sub(r_uy.mul(r_uy.z)), Vec3.init(0, 0, 1));
    const r_ux = safeNorm(r_uz.cross(r_uy).mul(side), Vec3.init(side, 0, 0));

    const ulna_prox_b = el.add(hx.mul(-0.0062 * br)).add(hy.mul(0.0025 * k)).add(hz.mul(0.0038 * br));
    const ulna_dist_b = wr.add(fx.mul(0.0012 * br)).add(fy.mul(-0.0048 * k)).add(fz.mul(-0.0114 * br));
    const u_vec = ulna_dist_b.sub(ulna_prox_b);
    const u_len = @max(vecLen(u_vec), 0.12);
    const u_uy = u_vec.mul(1.0 / u_len);
    const u_uz = safeNorm(hz.sub(u_uy.mul(hz.dot(u_uy))), Vec3.init(0, 0, 1));
    const u_ux = safeNorm(u_uz.cross(u_uy).mul(side), Vec3.init(side, 0, 0));

    const mapArm = struct {
        fn run(at: *const LandmarkAtlas, bone: Bone, orig: Vec3, ux: Vec3, uy: Vec3, uz: Vec3, lp: Vec3) Vec3 {
            return at.pt(bone, orig.add(ux.mul(lp.x)).add(uy.mul(lp.y)).add(uz.mul(lp.z)));
        }
    }.run;

    const h_dist_b = safeNorm(fy.add(Vec3.init(side * 0.14, -0.05, 0.08)), fy);
    const h_dors_b = safeNorm(Vec3.init(0, 0, 1).cross(h_dist_b).mul(side), Vec3.init(side, 0, 0));
    const h_rad_b = safeNorm(h_dist_b.cross(h_dors_b).mul(side), Vec3.init(0, 0, 1));

    const hsl = (sp.hand_len * (0.82 - 0.20 * sp.stylize_anime)) / 0.177;
    const hw = hsl * (0.82 - 0.18 * sp.stylize_anime + 0.08 * sp.sex);
    const hrob = 1.0 + 0.12 * (1.0 - sp.stylize_anime);
    const curl_k = 1.0 - 0.84 * sp.stylize_anime;

    const handPtB = struct {
        fn run(origin: Vec3, ax_r: Vec3, ax_d: Vec3, ax_l: Vec3, cr: f32, cd: f32, cl: f32) Vec3 {
            return origin.add(ax_r.mul(cr)).add(ax_d.mul(cd)).add(ax_l.mul(cl));
        }
    }.run;
    const handDirW = struct {
        fn run(at: *const LandmarkAtlas, bone: Bone, orig: Vec3, d: Vec3) Vec3 {
            return safeNorm(at.pt(bone, orig.add(d.mul(0.01))).sub(at.pt(bone, orig)), d);
        }
    }.run;

    const h_dist_w = handDirW(atlas, b_hd, wr, h_dist_b);
    const h_dors_w = handDirW(atlas, b_hd, wr, h_dors_b);
    const h_rad_w = handDirW(atlas, b_hd, wr, h_rad_b);

    const comp1 = mapArm(atlas, b_fa, rad_prox_b, r_ux, r_uy, r_uz, Vec3.init(0.0030 * br, r_len - 0.0020 * k, 0.0162 * br));
    const comp2 = mapArm(atlas, b_fa, rad_prox_b, r_ux, r_uy, r_uz, Vec3.init(0.0096 * br, r_len - 0.0040 * k, 0.0086 * br));
    const comp4 = mapArm(atlas, b_fa, rad_prox_b, r_ux, r_uy, r_uz, Vec3.init(0.0098 * br, r_len - 0.0015 * k, -0.0062 * br));
    const ulna_head_dors = mapArm(atlas, b_fa, ulna_prox_b, u_ux, u_uy, u_uz, Vec3.init(0.0068 * br, u_len - 0.0032 * k, 0.0005 * br));
    const carpal_dors_arch = atlas.pt(b_hd, handPtB(wr, h_rad_b, h_dors_b, h_dist_b, 0.0015 * hw, 0.0078 * hw, 0.0095 * hsl));

    const th_base_b = handPtB(wr, h_rad_b, h_dors_b, h_dist_b, 0.0190 * hw, (-0.0044 + 0.0035 * sp.stylize_anime) * hw, (0.0228 + 0.012 * sp.stylize_anime) * hsl);
    const th_mc_dir_b = safeNorm(h_rad_b.mul(0.50).add(h_dors_b.mul(-0.34 * curl_k)).add(h_dist_b.mul(0.796)), h_dist_b);
    const th_dors_raw_b = h_dors_b.mul(0.72).add(h_rad_b.mul(0.69));
    const th_dors_b = safeNorm(th_dors_raw_b.sub(th_mc_dir_b.mul(th_dors_raw_b.dot(th_mc_dir_b))), h_dors_b);
    const l_mc1 = 0.042 * hsl * (1.0 - 0.18 * sp.stylize_anime);
    const th_mcp_b = th_base_b.add(th_mc_dir_b.mul(l_mc1));

    const FSpec = struct { mc_base: [3]f32, mc_head: [3]f32, r_mc: f32 };
    const fspecs = [4]FSpec{
        .{ .mc_base = .{ 0.0092, 0.0006, 0.0258 }, .mc_head = .{ 0.0182, 0.0004, 0.0865 }, .r_mc = 0.0036 },
        .{ .mc_base = .{ -0.0002, 0.0020, 0.0262 }, .mc_head = .{ 0.0042, 0.0024, 0.0888 }, .r_mc = 0.0037 },
        .{ .mc_base = .{ -0.0082, 0.0008, 0.0260 }, .mc_head = .{ -0.0090, 0.0004, 0.0820 }, .r_mc = 0.0034 },
        .{ .mc_base = .{ -0.0150, -0.0014, 0.0252 }, .mc_head = .{ -0.0208, -0.0026, 0.0758 }, .r_mc = 0.0032 },
    };

    var mc_base: [4]Vec3 = undefined;
    var mc_mid: [4]Vec3 = undefined;
    var mc_head: [4]Vec3 = undefined;
    var mc_dors: [4]Vec3 = undefined;
    var r_mc: [4]f32 = undefined;
    for (fspecs, 0..) |fs, fi| {
        const mc0_b = handPtB(wr, h_rad_b, h_dors_b, h_dist_b, fs.mc_base[0] * hw, fs.mc_base[1] * hw, fs.mc_base[2] * hsl);
        const mc1_b = handPtB(wr, h_rad_b, h_dors_b, h_dist_b, fs.mc_head[0] * hw, fs.mc_head[1] * hw, fs.mc_head[2] * hsl);
        const mc_dir_b = safeNorm(mc1_b.sub(mc0_b), h_dist_b);
        const mc_dors_b = safeNorm(h_dors_b.sub(mc_dir_b.mul(h_dors_b.dot(mc_dir_b))), h_dors_b);
        const mc_mid_b = lerpV(mc0_b, mc1_b, 0.50).add(mc_dors_b.mul(0.0020 * hsl));

        mc_base[fi] = atlas.pt(b_hd, mc0_b.add(mc_dir_b.mul(0.0055 * hw)));
        mc_mid[fi] = atlas.pt(b_hd, mc_mid_b);
        mc_head[fi] = atlas.pt(b_hd, mc1_b);
        mc_dors[fi] = handDirW(atlas, b_hd, mc0_b, mc_dors_b);
        r_mc[fi] = fs.r_mc * hw * hrob;
    }

    return .{
        .h_dist = h_dist_w,
        .h_dors = h_dors_w,
        .h_palm = h_dors_w.mul(-1.0),
        .h_rad = h_rad_w,
        .h_uln = h_rad_w.mul(-1.0),
        .hsl = hsl,
        .hw = hw,
        .br = br,
        .comp1 = comp1,
        .comp2 = comp2,
        .comp4 = comp4,
        .ulna_head_dors = ulna_head_dors,
        .carpal_dors_arch = carpal_dors_arch,
        .th_base = atlas.pt(b_hd, th_base_b.add(th_mc_dir_b.mul(0.005 * hw))),
        .th_mc_mid = atlas.pt(b_hd, lerpV(th_base_b, th_mcp_b, 0.50)),
        .th_mcp = atlas.pt(b_hd, th_mcp_b),
        .th_dors = handDirW(atlas, b_hd, th_base_b, th_dors_b),
        .mc_base = mc_base,
        .mc_mid = mc_mid,
        .mc_head = mc_head,
        .mc_dors = mc_dors,
        .r_mc = r_mc,
    };
}

/// Estimates L2 muscle outward thickness multiplier matching `muscles/sculpt.zig` (`evalBioState`).
fn muscleOutScale(sp: spec.CharSpec, pcsa_gain: f32, sex_gain: f32, anime_soften: f32) f32 {
    const eff_mass = sp.muscle_mass * (1.0 + sex_gain * sp.sex) * (1.0 - anime_soften * sp.stylize_anime);
    const delta = (eff_mass - 1.0) * pcsa_gain;
    const bulge_m = std.math.clamp(sp.muscle_params.belly_bulge, 0.50, 1.65);
    return (if (delta >= 0.0) (1.0 + 0.95 * delta) else @max(0.26, 1.0 + 1.15 * delta)) * bulge_m;
}

/// Canonical public entry point preserved with zero breaking signature changes!
pub fn build(
    scene: *AnatomyScene,
    atlas: *const LandmarkAtlas,
    anc: *const ba.OsteoAnchors,
) !void {
    try buildAttached(scene, atlas, anc, null);
}

/// Extended entry point supporting optional real-time L2 `TissueSurfaceSnapper` BVH projection.
pub fn buildAttached(
    scene: *AnatomyScene,
    atlas: *const LandmarkAtlas,
    anc: *const ba.OsteoAnchors,
    surface: ?*const ba.TissueSurfaceSnapper,
) !void {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const sex = clamp01(sp.sex);
    const st = clamp01(sp.stylize_anime);
    const lean = clamp01((0.26 - sp.body_fat_pct) / 0.16);

    // Biological vascular caliber: crisp & fuller on lean athletic male, delicate & refined on female / anime
    const vr = (0.00158 + 0.00046 * sex + 0.00022 * lean) * k * (1.0 - 0.16 * st);

    // Regional L2 muscle & skeletal girth scaling so BOTH Male and Female hug muscle fascia flush!
    const m_neck = (0.88 + 0.12 * sex) * (1.0 - 0.44 * st) * muscleOutScale(sp, 0.42, 0.16, 0.26);
    const m_uarm = muscleOutScale(sp, 1.15, 0.18, 0.12);
    const m_farm = muscleOutScale(sp, 0.85, 0.14, 0.14);
    const m_thigh = muscleOutScale(sp, 1.10, 0.16, 0.12);
    const m_calf = muscleOutScale(sp, 1.10, 0.15, 0.16);

    const s_arm = (0.82 + 0.18 * sex) * (1.0 - 0.14 * st) * (0.55 + 0.45 * m_uarm);
    const s_farm = (0.83 + 0.17 * sex) * (1.0 - 0.14 * st) * (0.58 + 0.42 * m_farm);
    const s_leg = (0.86 + 0.14 * sex) * (1.0 - 0.12 * st) * (0.58 + 0.42 * m_thigh);
    const s_calf = (0.86 + 0.14 * sex) * (1.0 - 0.12 * st) * (0.56 + 0.44 * m_calf);

    const head_mask = spec.partBit(.head_neck);
    const torso_mask = spec.partBit(.torso);
    const neck_mask = head_mask | torso_mask;

    const up = Vec3.init(0, 1, 0);
    const down = Vec3.init(0, -1, 0);
    const ant = Vec3.init(0, 0, 1);
    const post = Vec3.init(0, 0, -1);

    for ([2]f32{ 1.0, -1.0 }) |side| {
        const si = ba.sideIdx(side);
        const lat = Vec3.init(side, 0, 0);
        const med = Vec3.init(-side, 0, 0);

        // Subtle deterministic left/right organic asymmetry (no mechanical mirror clones!)
        const asym_p: f32 = if (side > 0.0) 0.25 else 1.85;
        const asym_u: f32 = if (side > 0.0) 0.0 else 0.032;

        const arm_m = ba.armMask(side);
        const hand_m = ba.handMask(side);
        const leg_m = ba.legMask(side);
        const foot_m = ba.footMask(side);
        const arm_torso_m = arm_m | torso_mask;
        const arm_hand_m = arm_m | hand_m;
        const leg_torso_m = leg_m | torso_mask;
        const leg_foot_m = leg_m | foot_m;

        // =====================================================================
        // REGION A: HEAD & NECK (External Jugular, Post. Auricular, Anterior Jugular,
        //           Superficial Temporal Trunk + Frontal/Parietal Branches, Facial Vein)
        // =====================================================================
        {
            const mast = anc.mastoid[si];
            const gon = anc.gonial_angle[si];
            const mbody = anc.mandible_body_lat[si];
            const cl0 = anc.clavicle_curve[si][0];
            const cl1 = anc.clavicle_curve[si][1];
            const cl2 = anc.clavicle_curve[si][2];
            const z0 = anc.zygomatic_arch[si][0];
            const z2 = anc.zygomatic_arch[si][2];
            const z3 = anc.zygomatic_arch[si][3];

            // Reconstruct exact SCM outer-fascia trajectory from `head_neck.zig` (2C)
            const scm_in = (0.76 + 0.16 * sex) * (1.0 - 0.72 * st);
            const scm_s_orig = anc.sternum_line[0].add(Vec3.init(side * 0.0074 * k, -0.0034 * k, 0.0034 * k));
            const scm_s_ins = lerpV(mast, anc.superior_nuchal_line[si][4], 0.14).add(Vec3.init(side * 0.0016 * k, 0.0016 * k, -0.0006 * k));
            const scm_c_orig = lerpV(cl0, cl1, 0.76 - 0.18 * st).add(Vec3.init(0, 0.0092 * k, -0.0048 * k));

            const scm_upper = lerpV(scm_s_orig, scm_s_ins, 0.78).add(Vec3.init(side * 0.0062 * k * scm_in, 0.001 * k, 0.0045 * k * scm_in));
            const scm_mid = lerpV(scm_s_orig, scm_s_ins, 0.48).add(Vec3.init(side * 0.0064 * k * scm_in, 0.0, 0.0064 * k * scm_in));
            const scm_low_lat = lerpV(scm_c_orig, mast, 0.28).add(Vec3.init(side * 0.0048 * k * scm_in, 0.0, 0.0018 * k * scm_in));

            const scm_thick = (0.0046 * m_neck + 0.0012) * k;
            const out_scm_hi = safeNorm(Vec3.init(side * 0.86, 0.05, 0.50), lat);
            const out_scm_mid = safeNorm(Vec3.init(side * 0.78, 0.08, 0.62), lat);
            const out_scm_lo = safeNorm(Vec3.init(side * 0.52, 0.38, 0.76), ant);

            // 1. External Jugular Vein (EJV): Smooth anatomical sweep flush across outer SCM belly
            //    -> dives posteriorly into Supraclavicular Fossa BEHIND mid-clavicle (zero breaks, zero kinks!)
            const ejv_p0 = lerpV(gon, mast, 0.36).add(Vec3.init(side * 0.0090 * k, 0.0072 * k, -0.0018 * k));
            const ejv_p1 = lerpV(gon, mast, 0.22).add(Vec3.init(side * 0.0092 * k, -0.0090 * k, 0.0014 * k));
            const ejv_p2 = scm_upper.add(out_scm_hi.mul(scm_thick * 1.32)).add(Vec3.init(side * 0.0024 * k, -0.005 * k, 0.0022 * k));
            const ejv_p3 = scm_mid.add(out_scm_mid.mul(scm_thick * 1.38)).add(Vec3.init(side * 0.0046 * k, -0.006 * k, -0.0014 * k));
            const ejv_p4 = scm_low_lat.add(out_scm_mid.mul(scm_thick * 1.10)).add(Vec3.init(side * 0.0054 * k, -0.003 * k, -0.0018 * k));
            const ejv_p5 = lerpV(cl1, cl2, 0.58).add(Vec3.init(side * 0.0015 * k, 0.0145 * k, -0.0082 * k));
            const ejv_p6 = lerpV(cl1, cl2, 0.42).add(Vec3.init(0.0, 0.0028 * k, -0.0142 * k));

            const ejv_ctrl = [_]Vec3{ ejv_p0, ejv_p1, ejv_p2, ejv_p3, ejv_p4, ejv_p5, ejv_p6 };
            const ejv_nrms = [_]Vec3{ out_scm_hi, out_scm_hi, out_scm_hi, out_scm_mid, out_scm_mid, out_scm_lo, out_scm_lo };
            const ejv_amp = 0.0012 * k;
            const ejv_freq: f32 = 1.6;
            try emitSmoothVein(scene, surface, .{
                .name = "v_external_jugular",
                .ctrl = &ejv_ctrl,
                .normals = &ejv_nrms,
                .r_start = vr * 0.78,
                .r_end = vr * 1.06,
                .n_samples = 22,
                .meander_amp = ejv_amp,
                .meander_freq = ejv_freq,
                .phase = asym_p,
                .part_mask = neck_mask,
                .snap_lift_mm = 1.0,
            });

            // 1B. Posterior Auricular Tributary joining upper EJV in a crisp anatomical Y-fork
            const pa_join = evalTrunkMeanderPoint(&ejv_ctrl, &ejv_nrms, ejv_amp, ejv_freq, asym_p, 0.22 + asym_u * 0.5);
            const pa_ctrl = [_]Vec3{
                mast.add(Vec3.init(side * 0.0072 * k, 0.022 * k, -0.0075 * k)),
                mast.add(Vec3.init(side * 0.0076 * k, 0.006 * k, -0.0045 * k)),
                lerpV(mast, pa_join, 0.56).add(Vec3.init(side * 0.0032 * k, -0.001 * k, -0.002 * k)),
                pa_join,
            };
            const pa_nrms = [_]Vec3{ out_scm_hi, out_scm_hi, out_scm_hi, out_scm_hi };
            try emitSmoothVein(scene, surface, .{
                .name = "v_posterior_auricular",
                .ctrl = &pa_ctrl,
                .normals = &pa_nrms,
                .r_start = vr * 0.42,
                .r_end = vr * 0.64,
                .n_samples = 11,
                .meander_amp = 0.0009 * k,
                .meander_freq = 1.5,
                .phase = asym_p + 1.1,
                .start_taper = 0.72,
                .part_mask = head_mask,
                .snap_lift_mm = 0.95,
            });

            // 2. Anterior Jugular Vein — seated FLUSH along `m_sternohyoid` ribbon from `head_neck.zig` (ZERO anterior air gap!)
            const hyoid_pos = anc.hyoid.add(Vec3.init(0.0, 0.0044 * k, 0.0020 * k));
            const larynx_prom = (0.0014 + 0.0034 * sex) * (1.0 - 0.65 * st) * k;
            const sh_orig = anc.sternum_line[0].add(Vec3.init(side * 0.0062 * k, -0.0024 * k, -0.0010 * k));
            const sh_ins = hyoid_pos.add(Vec3.init(side * 0.0058 * k, 0.0016 * k, 0.0028 * k));
            const sh_mid = lerpV(sh_orig, sh_ins, 0.56).add(Vec3.init(side * 0.0005 * k, 0.0, 0.0032 * k + larynx_prom * 0.70));

            const out_ant_neck = safeNorm(Vec3.init(side * 0.30, 0.04, 0.95), ant);
            const ajv_p0 = sh_ins.add(Vec3.init(side * 0.0038 * k, 0.0110 * k, 0.0042 * k));
            const ajv_p1 = sh_ins.add(Vec3.init(side * 0.0048 * k, -0.0010 * k, 0.0046 * k));
            const ajv_p2 = sh_mid.add(Vec3.init(side * 0.0056 * k, 0.0, 0.0042 * k));
            const ajv_p3 = lerpV(sh_orig, sh_mid, 0.36).add(Vec3.init(side * 0.0068 * k, 0.0, 0.0044 * k));
            const ajv_p4 = lerpV(cl0, cl1, 0.34).add(Vec3.init(0.0, 0.0055 * k, -0.0040 * k));
            const ajv_ctrl = [_]Vec3{ ajv_p0, ajv_p1, ajv_p2, ajv_p3, ajv_p4 };
            const ajv_nrms = [_]Vec3{ out_ant_neck, out_ant_neck, out_ant_neck, out_ant_neck, out_scm_lo };
            try emitSmoothVein(scene, surface, .{
                .name = "v_anterior_jugular",
                .ctrl = &ajv_ctrl,
                .normals = &ajv_nrms,
                .r_start = vr * 0.40,
                .r_end = vr * 0.58,
                .n_samples = 14,
                .meander_amp = 0.0009 * k,
                .meander_freq = 1.8,
                .phase = asym_p + 2.4,
                .start_taper = 0.72,
                .part_mask = neck_mask,
                .snap_lift_mm = 0.95,
            });

            // 3. Superficial Temporal Vein (gliding cleanly OUTSIDE zygomatic arch -> meandering Frontal & Parietal fork!)
            const out_temp = safeNorm(Vec3.init(side * 0.94, 0.24, 0.14), lat);
            const out_front = safeNorm(Vec3.init(side * 0.62, 0.34, 0.71), ant);
            const out_par = safeNorm(Vec3.init(side * 0.86, 0.46, -0.20), lat);

            const tl0 = anc.temporal_line[si][0];
            const tl1 = anc.temporal_line[si][1];
            const tl2 = anc.temporal_line[si][2];
            const tl3 = anc.temporal_line[si][3];

            const stv_p0 = ejv_p0.add(Vec3.init(side * 0.0026 * k, 0.015 * k, 0.0025 * k));
            // Proud by ~3mm outside bare ivory zygomatic arch root
            const stv_p1 = z3.add(Vec3.init(side * 0.0084 * k, 0.0010 * k, -0.0015 * k));
            const stv_p2 = lerpV(z2, z3, 0.62).add(Vec3.init(side * 0.0096 * k, 0.019 * k, 0.0015 * k));
            const stv_fork = lerpV(z2, tl2, 0.48).add(Vec3.init(side * 0.0094 * k, 0.004 * k, 0.002 * k));

            const stv_trunk = [_]Vec3{ stv_p0, stv_p1, stv_p2, stv_fork };
            const stv_tnrm = [_]Vec3{ out_temp, out_temp, out_temp, out_temp };
            try emitSmoothVein(scene, surface, .{
                .name = "v_superficial_temporal",
                .ctrl = &stv_trunk,
                .normals = &stv_tnrm,
                .r_start = vr * 0.62,
                .r_end = vr * 0.56,
                .n_samples = 12,
                .meander_amp = 0.0011 * k,
                .meander_freq = 1.6,
                .phase = asym_p + 0.5,
                .part_mask = head_mask,
                .snap_lift_mm = 0.95,
            });

            // 3B. Superficial Temporal Frontal Branch (hugged snugly onto curved Frontalis curvature!)
            const stv_f_ctrl = [_]Vec3{
                stv_fork,
                lerpV(tl1, tl2, 0.25).add(out_temp.mul(0.0080 * k)).add(Vec3.init(0, -0.005 * k, 0.007 * k)),
                tl0.add(out_front.mul(0.0050 * k)).add(Vec3.init(-side * 0.002 * k, 0.008 * k, 0.006 * k)),
                tl0.add(Vec3.init(-side * 0.018 * k, 0.024 * k, 0.0135 * k)),
            };
            const stv_f_nrm = [_]Vec3{ out_temp, out_temp, out_front, out_front };
            try emitSmoothVein(scene, surface, .{
                .name = "v_temporal_frontal",
                .ctrl = &stv_f_ctrl,
                .normals = &stv_f_nrm,
                .r_start = vr * 0.52,
                .r_end = vr * 0.28,
                .n_samples = 14,
                .meander_amp = 0.0020 * k,
                .meander_freq = 2.5,
                .phase = asym_p + 1.3,
                .end_taper = 0.68,
                .part_mask = head_mask,
                .snap_lift_mm = 0.95,
            });

            // 3C. Superficial Temporal Parietal Branch (gliding over Temporal Fascia / Galea!)
            const stv_p_ctrl = [_]Vec3{
                stv_fork,
                lerpV(tl2, tl3, 0.35).add(out_temp.mul(0.0078 * k)).add(Vec3.init(0, 0.006 * k, -0.006 * k)),
                tl3.add(out_par.mul(0.0058 * k)).add(Vec3.init(-side * 0.002 * k, 0.020 * k, -0.005 * k)),
                tl3.add(Vec3.init(-side * 0.014 * k, 0.038 * k, -0.005 * k)),
            };
            const stv_p_nrm = [_]Vec3{ out_temp, out_temp, out_par, out_par };
            try emitSmoothVein(scene, surface, .{
                .name = "v_temporal_parietal",
                .ctrl = &stv_p_ctrl,
                .normals = &stv_p_nrm,
                .r_start = vr * 0.48,
                .r_end = vr * 0.28,
                .n_samples = 12,
                .meander_amp = 0.0019 * k,
                .meander_freq = 2.3,
                .phase = asym_p + 2.8,
                .end_taper = 0.68,
                .part_mask = head_mask,
                .snap_lift_mm = 0.95,
            });

            // 4. Facial Vein (snugly seated over Zygomaticus / Buccinator / anterior Masseter border — zero cheek gap!)
            const out_face = safeNorm(Vec3.init(side * 0.58, 0.04, 0.81), ant);
            const fv_p0 = atlas.pt(.head, Vec3.init(side * sp.eye_x * 0.56, sp.yEye() - 0.015 * k, sp.head_d * 0.420));
            const fv_p1 = z0.add(Vec3.init(-side * 0.013 * k, -0.015 * k, 0.0158 * k));
            const fv_p2 = lerpV(z0, mbody, 0.54).add(Vec3.init(side * 0.0092 * k, -0.002 * k, 0.0148 * k));
            const fv_p3 = mbody.add(Vec3.init(side * 0.0102 * k, -0.006 * k, 0.0080 * k));
            const fv_p4 = lerpV(mbody, ejv_p2, 0.68).add(Vec3.init(side * 0.0032 * k, -0.007 * k, 0.0042 * k));
            const fv_ctrl = [_]Vec3{ fv_p0, fv_p1, fv_p2, fv_p3, fv_p4 };
            const fv_nrm = [_]Vec3{ out_face, out_face, out_face, out_face, out_scm_hi };
            try emitSmoothVein(scene, surface, .{
                .name = "v_facial",
                .ctrl = &fv_ctrl,
                .normals = &fv_nrm,
                .r_start = vr * 0.34,
                .r_end = vr * 0.58,
                .n_samples = 14,
                .meander_amp = 0.0013 * k,
                .meander_freq = 1.9,
                .phase = asym_p + 0.8,
                .start_taper = 0.70,
                .part_mask = head_mask,
                .snap_lift_mm = 0.95,
            });
        }

        // =====================================================================
        // REGION B: UPPER LIMB & HAND (27-Bone Synced Interweaving Dorsal Hand Plexus,
        //           Snug Cephalic, Accessory Cephalic, Basilic, Oblique Median Cubital & Antebrachial)
        // =====================================================================
        {
            const hr = buildHandVeinRig(atlas, side);
            const hw = hr.hw;
            const elbow_mid = lerpV(anc.hum_med_epi[si], anc.hum_lat_epi[si], 0.5);
            const wrist_mid = lerpV(anc.radial_styloid[si], anc.ulnar_styloid[si], 0.5);

            const ua_down = safeNorm(elbow_mid.sub(anc.hum_head[si]), down);
            const ua_up = ua_down.mul(-1.0);
            const lat_raw = anc.hum_lat_epi[si].sub(anc.hum_med_epi[si]);
            const ua_lat = safeNorm(lat_raw.sub(ua_down.mul(lat_raw.dot(ua_down))), lat);
            const ua_med = ua_lat.mul(-1.0);
            const ua_ant = safeNorm(ua_down.cross(ua_lat).mul(side), ant);
            const ua_post = ua_ant.mul(-1.0);

            const fa_down = safeNorm(wrist_mid.sub(elbow_mid), ua_down);
            const dors_raw = anc.carpal_dorsal[si].sub(anc.carpal_volar[si]);
            const hand_dors = safeNorm(dors_raw.sub(fa_down.mul(dors_raw.dot(fa_down))), lat);
            const hand_palm = hand_dors.mul(-1.0);
            const rad_raw = anc.radial_styloid[si].sub(anc.ulnar_styloid[si]);
            const hand_rad = safeNorm(rad_raw.sub(fa_down.mul(rad_raw.dot(fa_down))), ant);
            const hand_uln = hand_rad.mul(-1.0);

            const fa_mid_rad = safeNorm(ua_lat.mul(0.55).add(ua_ant.mul(0.45)).add(hand_rad.mul(0.50)), hand_rad);
            const fa_mid_flex = safeNorm(ua_ant.mul(0.50).add(ua_med.mul(0.50)).add(hand_palm.mul(0.45)), hand_palm);
            const fa_mid_ext = safeNorm(ua_post.mul(0.45).add(ua_lat.mul(0.55)).add(hand_dors.mul(0.50)), hand_dors);

            const hs = anc.hum_shaft[si];
            const rs = anc.radius_shaft[si];
            const us = anc.ulna_shaft[si];

            // --- B1. DORSAL VENOUS NETWORK OF HAND (Crisply riding ABOVE 27-bone MC2-MC5 extensor tendons!) ---
            const lift_mc0 = hr.r_mc[0] + 0.0034 * hw;
            const lift_mc1 = hr.r_mc[1] + 0.0035 * hw;
            const lift_mc2 = hr.r_mc[2] + 0.0033 * hw;
            const lift_mc3 = hr.r_mc[3] + 0.0031 * hw;

            const arch_rad_wrist = hr.comp1.add(hr.h_dors.mul(0.0032 * hw)).add(hr.h_rad.mul(0.0014 * hw));
            const arch_snuff = lerpV(hr.th_base, hr.mc_base[0], 0.48)
                .add(hr.h_dors.mul(0.0066 * hw))
                .add(hr.h_rad.mul(0.0020 * hw));
            const arch_mc2 = lerpV(hr.mc_mid[0], hr.mc_head[0], 0.30).add(hr.mc_dors[0].mul(lift_mc0));
            const arch_mc23 = lerpV(
                lerpV(hr.mc_mid[0], hr.mc_head[0], 0.56),
                lerpV(hr.mc_mid[1], hr.mc_head[1], 0.60),
                0.50,
            ).add(hr.h_dors.mul(lift_mc1 * 1.03));
            const arch_mc34 = lerpV(
                lerpV(hr.mc_mid[1], hr.mc_head[1], 0.44),
                lerpV(hr.mc_mid[2], hr.mc_head[2], 0.52),
                0.52,
            ).add(hr.h_dors.mul(lift_mc2 * 1.02));
            const arch_mc45 = lerpV(
                lerpV(hr.mc_mid[2], hr.mc_head[2], 0.40),
                lerpV(hr.mc_mid[3], hr.mc_head[3], 0.46),
                0.55,
            ).add(hr.h_dors.mul(lift_mc3 * 1.02));
            const arch_mc5_prox = lerpV(hr.mc_base[3], hr.mc_mid[3], 0.36)
                .add(hr.mc_dors[3].mul(lift_mc3 * 0.96))
                .add(hr.h_uln.mul(0.0012 * hw));
            const arch_uln_wrist = hr.ulna_head_dors
                .add(hr.h_dors.mul(0.0022 * hw))
                .add(hr.h_uln.mul(0.0018 * hw));

            const darch_ctrl = [_]Vec3{
                arch_rad_wrist,
                arch_snuff,
                arch_mc2,
                arch_mc23,
                arch_mc34,
                arch_mc45,
                arch_mc5_prox,
                arch_uln_wrist,
            };
            const darch_nrm = [_]Vec3{ hr.h_dors, hr.h_dors, hr.mc_dors[0], hr.h_dors, hr.h_dors, hr.h_dors, hr.mc_dors[3], hr.h_dors };
            const darch_amp = 0.0012 * hw;
            const darch_freq: f32 = 2.6;
            try emitSmoothVein(scene, surface, .{
                .name = "v_dorsal_hand_arch",
                .ctrl = &darch_ctrl,
                .normals = &darch_nrm,
                .r_start = vr * 0.62,
                .r_end = vr * 0.54,
                .n_samples = 24,
                .meander_amp = darch_amp,
                .meander_freq = darch_freq,
                .phase = asym_p + 0.4,
                .part_mask = hand_m,
                .snap_lift_mm = 0.80,
            });

            // --- B2. Dorsal Metacarpal, Thumb, 5th Digit & Interweaving Diamond Branches (`veins_tendons_hand_anatomy_skin_clay.png`!) ---
            const th_join = evalTrunkMeanderPoint(&darch_ctrl, &darch_nrm, darch_amp, darch_freq, asym_p + 0.4, 0.16);
            const v_th_ctrl = [_]Vec3{
                hr.th_mcp.add(hr.th_dors.mul(0.0056 * hw)),
                hr.th_mc_mid.add(hr.th_dors.mul(0.0062 * hw)),
                lerpV(hr.th_base, th_join, 0.55).add(hr.h_dors.mul(0.0058 * hw)),
                th_join,
            };
            const v_th_nrm = [_]Vec3{ hr.th_dors, hr.th_dors, hr.h_dors, hr.h_dors };
            try emitSmoothVein(scene, surface, .{
                .name = "v_hand_dorsal_thumb",
                .ctrl = &v_th_ctrl,
                .normals = &v_th_nrm,
                .r_start = vr * 0.30,
                .r_end = vr * 0.48,
                .n_samples = 11,
                .meander_amp = 0.0008 * hw,
                .meander_freq = 1.6,
                .phase = asym_p + 1.5,
                .start_taper = 0.70,
                .part_mask = hand_m,
                .snap_lift_mm = 0.78,
            });

            // 5th Digit Dorsal Digital Tributary draining into ulnar dorsal arch
            const d5_join = evalTrunkMeanderPoint(&darch_ctrl, &darch_nrm, darch_amp, darch_freq, asym_p + 0.4, 0.82);
            const v_d5_ctrl = [_]Vec3{
                hr.mc_head[3].add(hr.mc_dors[3].mul(hr.r_mc[3] + 0.0022 * hw)).add(hr.h_uln.mul(0.0018 * hw)),
                hr.mc_mid[3].add(hr.mc_dors[3].mul(lift_mc3)).add(hr.h_uln.mul(0.0020 * hw)),
                d5_join,
            };
            const v_d5_nrm = [_]Vec3{ hr.mc_dors[3], hr.mc_dors[3], hr.h_dors };
            try emitSmoothVein(scene, surface, .{
                .name = "v_hand_dorsal_pinky",
                .ctrl = &v_d5_ctrl,
                .normals = &v_d5_nrm,
                .r_start = vr * 0.24,
                .r_end = vr * 0.42,
                .n_samples = 10,
                .meander_amp = 0.0007 * hw,
                .meander_freq = 1.5,
                .phase = asym_p + 2.7,
                .start_taper = 0.68,
                .part_mask = hand_m,
                .snap_lift_mm = 0.78,
            });

            const web_u = [3]f32{ 0.41, 0.56, 0.70 };
            for (0..3) |wi| {
                const f0 = wi;
                const f1 = wi + 1;
                const web_head = lerpV(hr.mc_head[f0], hr.mc_head[f1], 0.50).add(hr.h_dors.mul(hr.r_mc[f0] + 0.0024 * hw));
                const web_mid = lerpV(
                    lerpV(hr.mc_mid[f0], hr.mc_head[f0], 0.72),
                    lerpV(hr.mc_mid[f1], hr.mc_head[f1], 0.72),
                    0.50,
                ).add(hr.h_dors.mul(hr.r_mc[f0] + 0.0030 * hw));
                const arch_j = evalTrunkMeanderPoint(&darch_ctrl, &darch_nrm, darch_amp, darch_freq, asym_p + 0.4, web_u[wi]);
                const dmv_ctrl = [_]Vec3{
                    web_head.add(hr.h_dist.mul(0.0065 * hw)),
                    web_head,
                    web_mid,
                    arch_j,
                };
                const dmv_nrm = [_]Vec3{ hr.h_dors, hr.h_dors, hr.h_dors, hr.h_dors };
                try emitSmoothVein(scene, surface, .{
                    .name = "v_hand_dorsal_metacarpal",
                    .ctrl = &dmv_ctrl,
                    .normals = &dmv_nrm,
                    .r_start = vr * 0.26,
                    .r_end = vr * 0.44,
                    .n_samples = 10,
                    .meander_amp = 0.0008 * hw,
                    .meander_freq = 1.8,
                    .phase = asym_p + @as(f32, @floatFromInt(wi)) * 1.35,
                    .start_taper = 0.68,
                    .part_mask = hand_m,
                    .snap_lift_mm = 0.78,
                });
            }

            // Proximal central dorsal drainage trunk (from MC3 arch apex cleanly OVER carpal retinaculum -> Accessory Cephalic!)
            const dprox_start = evalTrunkMeanderPoint(&darch_ctrl, &darch_nrm, darch_amp, darch_freq, asym_p + 0.4, 0.52);
            const dprox_end = hr.comp4.add(hr.h_dors.mul(0.0036 * hw)).add(hr.h_rad.mul(0.0018 * hw));
            const dprox_mid = lerpV(hr.mc_base[1], hr.mc_mid[1], 0.48).add(hr.h_dors.mul(lift_mc1 * 1.12));
            const dprox_carpal = hr.carpal_dors_arch.add(hr.h_dors.mul(0.0045 * hw));
            const dprox_ctrl = [_]Vec3{
                dprox_start,
                dprox_mid,
                dprox_carpal,
                dprox_end,
            };
            const dprox_nrm = [_]Vec3{ hr.h_dors, hr.h_dors, hr.h_dors, hr.h_dors };
            try emitSmoothVein(scene, surface, .{
                .name = "v_hand_dorsal_proximal",
                .ctrl = &dprox_ctrl,
                .normals = &dprox_nrm,
                .r_start = vr * 0.48,
                .r_end = vr * 0.54,
                .n_samples = 12,
                .meander_amp = 0.0011 * hw,
                .meander_freq = 1.6,
                .phase = asym_p + 2.1,
                .part_mask = hand_m,
                .snap_lift_mm = 0.80,
            });

            // Diagonal interweaving Y-strut across dorsal hand (MC2 arch -> central carpal confluence, matching Ref 3!)
            const ddiag_start = evalTrunkMeanderPoint(&darch_ctrl, &darch_nrm, darch_amp, darch_freq, asym_p + 0.4, 0.30);
            const ddiag_end = lerpV(dprox_mid, dprox_carpal, 0.52);
            const ddiag_ctrl = [_]Vec3{
                ddiag_start,
                lerpV(hr.mc_base[0], hr.mc_mid[1], 0.52).add(hr.h_dors.mul(lift_mc0 * 1.10)),
                ddiag_end,
            };
            const ddiag_nrm = [_]Vec3{ hr.h_dors, hr.h_dors, hr.h_dors };
            try emitSmoothVein(scene, surface, .{
                .name = "v_hand_dorsal_oblique",
                .ctrl = &ddiag_ctrl,
                .normals = &ddiag_nrm,
                .r_start = vr * 0.42,
                .r_end = vr * 0.48,
                .n_samples = 10,
                .meander_amp = 0.0008 * hw,
                .meander_freq = 1.4,
                .phase = asym_p + 0.9,
                .part_mask = hand_m,
                .snap_lift_mm = 0.80,
            });

            // --- B3. CEPHALIC VEIN (Snug along radial wrist -> Brachioradialis -> lateral cubital ->
            //         proud on lateral bicipital groove -> Deltopectoral Groove seated clearly between Pec & Deltoid!) ---
            const cl2 = anc.clavicle_curve[si][2];
            const cl3 = anc.clavicle_curve[si][3];
            const pec_clav_lat = lerpV(cl2, cl3, 0.74).add(Vec3.init(0.0, -0.004 * k, 0.004 * k));
            const delto_groove_lo = anc.deltoid_tub[si]
                .add(ua_up.mul(0.044 * k))
                .add(ua_ant.mul(0.0265 * s_arm * k))
                .add(ua_med.mul(0.0135 * k));
            const delto_groove_hi = lerpV(anc.bicipital_groove[si], pec_clav_lat, 0.52)
                .add(ant.mul(0.0235 * s_arm * k))
                .add(up.mul(0.004 * k));
            const infraclav = pec_clav_lat.add(Vec3.init(-side * 0.008 * k, -0.013 * k, 0.010 * k));

            const ceph_n0 = safeNorm(hr.h_dors.mul(0.55).add(hr.h_rad.mul(0.84)), hr.h_rad);
            const ceph_n1 = safeNorm(hand_rad.mul(0.78).add(hand_dors.mul(0.42)), hand_rad);
            const ceph_n2 = safeNorm(fa_mid_rad.mul(0.72).add(ua_ant.mul(0.68)), fa_mid_rad);
            const ceph_n3 = safeNorm(ua_ant.mul(0.78).add(ua_lat.mul(0.62)), ua_ant);
            const ceph_n4 = safeNorm(ua_ant.mul(0.88).add(ua_lat.mul(0.46)), ua_ant);
            const ceph_n5 = ant;

            const ceph_ctrl = [_]Vec3{
                arch_rad_wrist,
                // Hugs distal radius styloid/Brachioradialis tendon tightly (ZERO floating gap!)
                rs[4].add(hand_rad.mul(0.0088 * s_farm * k)).add(hand_dors.mul(0.0032 * k)),
                rs[3].add(hand_rad.mul(0.0128 * s_farm * k)).add(hand_palm.mul(0.0018 * k)),
                rs[2].add(fa_mid_rad.mul(0.0200 * s_farm * k)).add(hand_palm.mul(0.0038 * k)),
                rs[1].add(fa_mid_rad.mul(0.0236 * s_farm * k)).add(ua_ant.mul(0.0056 * k)),
                // Lateral cubital fossa (clearly proud of Brachioradialis medial border!)
                elbow_mid.add(ua_lat.mul(0.0210 * s_farm * k)).add(ua_ant.mul(0.0218 * s_arm * k)),
                // Lateral bicipital groove (continuous & clear over Biceps Long / Brachialis sulcus!)
                hs[3].add(ua_lat.mul(0.0262 * s_arm * k)).add(ua_ant.mul(0.0264 * s_arm * k)),
                hs[2].add(ua_lat.mul(0.0268 * s_arm * k)).add(ua_ant.mul(0.0285 * s_arm * k)),
                delto_groove_lo,
                delto_groove_hi,
                infraclav,
            };
            const ceph_nrms = [_]Vec3{ ceph_n0, ceph_n1, ceph_n1, ceph_n2, ceph_n2, ceph_n3, ceph_n3, ceph_n4, ceph_n4, ceph_n5, ceph_n5 };
            const ceph_amp = 0.0018 * k;
            const ceph_freq: f32 = 3.2;
            try emitSmoothVein(scene, surface, .{
                .name = "v_cephalic",
                .ctrl = &ceph_ctrl,
                .normals = &ceph_nrms,
                .r_start = vr * 0.62,
                .r_end = vr * 1.10,
                .n_samples = 32,
                .meander_amp = ceph_amp,
                .meander_freq = ceph_freq,
                .phase = asym_p,
                .part_mask = arm_torso_m,
                .snap_lift_mm = 1.05,
            });

            // --- B4. ACCESSORY CEPHALIC VEIN (Flush across dorsal wrist retinaculum -> oblique forearm -> Cephalic!) ---
            const acc_join = evalTrunkMeanderPoint(&ceph_ctrl, &ceph_nrms, ceph_amp, ceph_freq, asym_p, 0.44 + asym_u * 0.5);
            const acc_ctrl = [_]Vec3{
                dprox_end,
                // Hugs distal radius/ulna dorsal extensor tendons flush (ZERO floating loop!)
                lerpV(rs[4], us[4], 0.34).add(hand_dors.mul(0.0082 * s_farm * k)).add(hand_rad.mul(0.0012 * k)),
                lerpV(rs[3], us[3], 0.24).add(hand_dors.mul(0.0132 * s_farm * k)).add(hand_rad.mul(0.0038 * k)),
                rs[2].add(fa_mid_ext.mul(0.0168 * s_farm * k)).add(hand_rad.mul(0.0080 * k)),
                rs[1].add(fa_mid_rad.mul(0.0218 * s_farm * k)).add(hand_dors.mul(0.0056 * k)),
                acc_join,
            };
            const acc_nrms = [_]Vec3{ hr.h_dors, hand_dors, hand_dors, fa_mid_ext, ceph_n2, ceph_n3 };
            try emitSmoothVein(scene, surface, .{
                .name = "v_accessory_cephalic",
                .ctrl = &acc_ctrl,
                .normals = &acc_nrms,
                .r_start = vr * 0.46,
                .r_end = vr * 0.66,
                .n_samples = 18,
                .meander_amp = 0.0015 * k,
                .meander_freq = 2.3,
                .phase = asym_p + 1.9,
                .part_mask = arm_hand_m,
                .snap_lift_mm = 1.0,
            });

            // --- B5. BASILIC VEIN (Silky wrap over ulnar head -> FCU -> medial elbow -> medial bicipital groove -> Basilic Hiatus!) ---
            const bas_n0 = safeNorm(hr.h_dors.mul(0.45).add(hr.h_uln.mul(0.89)), hr.h_uln);
            const bas_n1 = safeNorm(hand_uln.mul(0.74).add(hand_palm.mul(0.67)), hand_uln);
            const bas_n2 = safeNorm(fa_mid_flex.mul(0.75).add(ua_med.mul(0.66)), fa_mid_flex);
            const bas_n3 = safeNorm(ua_med.mul(0.74).add(ua_ant.mul(0.67)), ua_med);

            const bas_u3 = us[3].add(hand_uln.mul(0.0080 * s_farm * k)).add(hand_palm.mul(0.0046 * k));
            const bas_u4 = lerpV(arch_uln_wrist, bas_u3, 0.42).add(hand_uln.mul(0.0020 * k)).add(hand_dors.mul(0.0008 * k));
            const bas_ctrl = [_]Vec3{
                arch_uln_wrist,
                // Silky transition around distal ulna head onto ulnar FCU margin (ZERO wrist bend!)
                bas_u4,
                bas_u3,
                us[2].add(hand_uln.mul(0.0118 * s_farm * k)).add(hand_palm.mul(0.0128 * s_farm * k)),
                us[1].add(fa_mid_flex.mul(0.0205 * s_farm * k)).add(hand_uln.mul(0.0068 * k)),
                // Medial cubital border (clearly visible over Pronator Teres / medial epicondyle!)
                elbow_mid.add(ua_med.mul(0.0185 * s_farm * k)).add(ua_ant.mul(0.0190 * s_arm * k)),
                // Medial bicipital groove (continuous & clear over Biceps Short medial edge!)
                hs[3].add(ua_med.mul(0.0210 * s_arm * k)).add(ua_ant.mul(0.0218 * s_arm * k)),
                hs[2].add(ua_med.mul(0.0218 * s_arm * k)).add(ua_ant.mul(0.0180 * s_arm * k)),
                // Basilic hiatus (dives cleanly inward at mid-upper medial arm)
                lerpV(hs[1], hs[2], 0.36).add(ua_med.mul(0.0155 * s_arm * k)).add(ua_ant.mul(0.0100 * k)),
            };
            const bas_nrms = [_]Vec3{ bas_n0, bas_n0, bas_n1, bas_n1, bas_n2, bas_n3, bas_n3, bas_n3, bas_n3 };
            const bas_amp = 0.0017 * k;
            const bas_freq: f32 = 2.9;
            try emitSmoothVein(scene, surface, .{
                .name = "v_basilic",
                .ctrl = &bas_ctrl,
                .normals = &bas_nrms,
                .r_start = vr * 0.54,
                .r_end = vr * 1.02,
                .n_samples = 28,
                .meander_amp = bas_amp,
                .meander_freq = bas_freq,
                .phase = asym_p + 0.9,
                .part_mask = arm_m,
                .snap_lift_mm = 1.05,
            });

            // --- B6. MEDIAN CUBITAL VEIN (Crisp uninterrupted ~40-deg oblique bridge OVER bicipital aponeurosis!) ---
            const cub_start = evalTrunkMeanderPoint(&ceph_ctrl, &ceph_nrms, ceph_amp, ceph_freq, asym_p, 0.36 - asym_u * 0.3);
            const cub_end = evalTrunkMeanderPoint(&bas_ctrl, &bas_nrms, bas_amp, bas_freq, asym_p + 0.9, 0.69 + asym_u * 0.4);
            const cub_mid1 = lerpV(cub_start, cub_end, 0.35).add(ua_ant.mul(0.0056 * s_farm * k));
            const cub_mid2 = lerpV(cub_start, cub_end, 0.68).add(ua_ant.mul(0.0052 * s_farm * k));
            const cub_ctrl = [_]Vec3{ cub_start, cub_mid1, cub_mid2, cub_end };
            const cub_nrms = [_]Vec3{ ceph_n3, ua_ant, ua_ant, bas_n3 };
            const cub_amp = 0.0010 * k;
            const cub_freq: f32 = 1.4;
            try emitSmoothVein(scene, surface, .{
                .name = "v_median_cubital",
                .ctrl = &cub_ctrl,
                .normals = &cub_nrms,
                .r_start = vr * 0.70,
                .r_end = vr * 0.84,
                .n_samples = 14,
                .meander_amp = cub_amp,
                .meander_freq = cub_freq,
                .phase = asym_p + 2.2,
                .part_mask = arm_m,
                .snap_lift_mm = 1.0,
            });

            // --- B7. MEDIAN ANTEBRACHIAL VEIN (Volar wrist -> anterior forearm -> joins Median Cubital in classic M-plexus!) ---
            const mab_join = evalTrunkMeanderPoint(&cub_ctrl, &cub_nrms, cub_amp, cub_freq, asym_p + 2.2, 0.46);
            const mab_ctrl = [_]Vec3{
                anc.carpal_volar[si].add(hand_palm.mul(0.0048 * s_farm * k)).add(hand_rad.mul(0.0015 * k)),
                lerpV(rs[4], us[4], 0.48).add(hand_palm.mul(0.0085 * s_farm * k)),
                lerpV(rs[3], us[3], 0.50).add(hand_palm.mul(0.0120 * s_farm * k)),
                lerpV(rs[2], us[2], 0.48).add(hand_palm.mul(0.0168 * s_farm * k)),
                lerpV(rs[1], us[1], 0.46).add(fa_mid_flex.mul(0.0195 * s_farm * k)).add(ua_ant.mul(0.0036 * k)),
                mab_join,
            };
            const mab_nrms = [_]Vec3{ hand_palm, hand_palm, hand_palm, hand_palm, fa_mid_flex, ua_ant };
            const mab_amp = 0.0018 * k;
            const mab_freq: f32 = 2.5;
            try emitSmoothVein(scene, surface, .{
                .name = "v_median_antebrachial",
                .ctrl = &mab_ctrl,
                .normals = &mab_nrms,
                .r_start = vr * 0.40,
                .r_end = vr * 0.64,
                .n_samples = 18,
                .meander_amp = mab_amp,
                .meander_freq = mab_freq,
                .phase = asym_p + 3.1,
                .start_taper = 0.70,
                .part_mask = arm_hand_m,
                .snap_lift_mm = 1.0,
            });

            // --- B8. Forearm Communicating Tributary (delicate oblique link from Median Antebrachial -> Cephalic) ---
            const fc_start = evalTrunkMeanderPoint(&mab_ctrl, &mab_nrms, mab_amp, mab_freq, asym_p + 3.1, 0.38);
            const fc_end = evalTrunkMeanderPoint(&ceph_ctrl, &ceph_nrms, ceph_amp, ceph_freq, asym_p, 0.28);
            const fc_mid = lerpV(fc_start, fc_end, 0.50).add(safeNorm(hand_palm.add(hand_rad), hand_palm).mul(0.0024 * s_farm * k));
            const fc_ctrl = [_]Vec3{ fc_start, fc_mid, fc_end };
            const fc_nrm = [_]Vec3{ hand_palm, fa_mid_rad, ceph_n2 };
            try emitSmoothVein(scene, surface, .{
                .name = "v_forearm_communicating",
                .ctrl = &fc_ctrl,
                .normals = &fc_nrm,
                .r_start = vr * 0.34,
                .r_end = vr * 0.46,
                .n_samples = 10,
                .meander_amp = 0.0010 * k,
                .meander_freq = 1.4,
                .phase = asym_p + 0.6,
                .part_mask = arm_m,
                .snap_lift_mm = 0.95,
            });
        }

        // =====================================================================
        // REGION C: LOWER LIMB & FOOT (Dorsal Foot Venous Arch + Metatarsal Tributaries,
        //           Snug Great Saphenous + Leg Arch + Anterior Accessory Saphenous,
        //           Exact Achilles- & Sural-Groove-Hugging Small Saphenous + Giacomini)
        // =====================================================================
        {
            const med_mal = anc.med_malleolus[si];
            const lat_mal = anc.lat_malleolus[si];
            const calc = anc.calcaneal_tub[si];
            const nav = anc.navicular_arch[si];
            const mt5 = anc.metatarsal5_base[si];
            const med_kn = anc.fem_med_condyle[si];
            const lat_kn = anc.fem_lat_condyle[si];
            const fem_me = anc.fem_med_epi[si];
            const pes = anc.pes_anserinus[si];
            const pat_med = anc.patella_med[si];
            const kn_mid = lerpV(med_kn, lat_kn, 0.5);
            const fs = anc.fem_shaft[si];
            const tc = anc.tibia_crest[si];

            // --- C1. DORSAL VENOUS ARCH OF FOOT (Cleanly gliding OVER MT1..MT5 EHL/EDL extensor tendons!) ---
            const f_mt0 = lerpV(anc.mt_base_dorsal[si][0], anc.mt_head_dorsal[si][0], 0.42).add(up.mul(0.0064 * k)).add(med.mul(0.0028 * k));
            const f_mt1 = lerpV(anc.mt_base_dorsal[si][1], anc.mt_head_dorsal[si][1], 0.58).add(up.mul(0.0074 * k));
            const f_mt2 = lerpV(anc.mt_base_dorsal[si][2], anc.mt_head_dorsal[si][2], 0.62).add(up.mul(0.0070 * k));
            const f_mt3 = lerpV(anc.mt_base_dorsal[si][3], anc.mt_head_dorsal[si][3], 0.54).add(up.mul(0.0064 * k));
            const f_mt4 = lerpV(anc.mt_base_dorsal[si][4], anc.mt_head_dorsal[si][4], 0.36).add(up.mul(0.0054 * k)).add(lat.mul(0.0028 * k));

            const f_med_marg = nav.add(up.mul(0.0052 * k)).add(med.mul(0.0040 * k)).add(ant.mul(0.003 * k));
            const f_lat_marg = mt5.add(up.mul(0.0048 * k)).add(lat.mul(0.0046 * k));

            const farch_ctrl = [_]Vec3{ f_med_marg, f_mt0, f_mt1, f_mt2, f_mt3, f_mt4, f_lat_marg };
            const farch_nrm = [_]Vec3{
                safeNorm(med.mul(0.55).add(up.mul(0.84)), up),
                up,
                up,
                up,
                up,
                up,
                safeNorm(lat.mul(0.55).add(up.mul(0.84)), up),
            };
            const farch_amp = 0.0012 * k;
            const farch_freq: f32 = 2.4;
            try emitSmoothVein(scene, surface, .{
                .name = "v_dorsal_foot_arch",
                .ctrl = &farch_ctrl,
                .normals = &farch_nrm,
                .r_start = vr * 0.62,
                .r_end = vr * 0.52,
                .n_samples = 22,
                .meander_amp = farch_amp,
                .meander_freq = farch_freq,
                .phase = asym_p + 0.7,
                .part_mask = foot_m,
                .snap_lift_mm = 0.85,
            });

            // --- C2. Foot Dorsal Metatarsal Tributaries ---
            const fweb_u = [3]f32{ 0.28, 0.48, 0.68 };
            for (0..3) |wi| {
                const h_mid = lerpV(anc.mt_head_dorsal[si][wi], anc.mt_head_dorsal[si][wi + 1], 0.50).add(up.mul(0.0038 * k));
                const join = evalTrunkMeanderPoint(&farch_ctrl, &farch_nrm, farch_amp, farch_freq, asym_p + 0.7, fweb_u[wi]);
                const fmv_ctrl = [_]Vec3{
                    h_mid.add(ant.mul(0.007 * k)).add(down.mul(0.001 * k)),
                    h_mid,
                    lerpV(h_mid, join, 0.52).add(up.mul(0.0018 * k)),
                    join,
                };
                const fmv_nrm = [_]Vec3{ up, up, up, up };
                try emitSmoothVein(scene, surface, .{
                    .name = "v_foot_dorsal_metatarsal",
                    .ctrl = &fmv_ctrl,
                    .normals = &fmv_nrm,
                    .r_start = vr * 0.28,
                    .r_end = vr * 0.42,
                    .n_samples = 10,
                    .meander_amp = 0.0009 * k,
                    .meander_freq = 1.6,
                    .phase = asym_p + @as(f32, @floatFromInt(wi)) * 1.4,
                    .start_taper = 0.68,
                    .part_mask = foot_m,
                    .snap_lift_mm = 0.82,
                });
            }

            // --- C3. GREAT SAPHENOUS VEIN (Medial foot -> anterior to medial malleolus -> snug medial shin ->
            //         posteromedial knee -> anteromedial thigh hugging Sartorius/VMO -> Saphenous Opening!) ---
            const n_med_ant = safeNorm(med.mul(0.76).add(ant.mul(0.65)), med);
            const n_med_shin = safeNorm(med.mul(0.92).add(ant.mul(0.39)), med);
            const n_med_post = safeNorm(med.mul(0.86).add(post.mul(0.51)), med);
            const n_thigh_am = safeNorm(med.mul(0.64).add(ant.mul(0.77)), ant);

            const gsv_p0 = f_med_marg;
            // Classic landmark: ~9mm ANTERIOR to medial malleolus, hugging cortex tightly
            const gsv_p1 = med_mal.add(ant.mul(0.0095 * k)).add(med.mul(0.0032 * k)).add(up.mul(0.001 * k));
            // Distal medial shin: hugs subcutaneous medial tibia (lean, zero medial air gap!)
            const gsv_p2 = lerpV(med_mal, pes, 0.28).add(med.mul(0.0046 * s_calf * k)).add(ant.mul(0.0015 * k));
            // Mid medial shin: rides anterior border of medial Soleus/Gastrocnemius belly (tight, zero gap!)
            const gsv_p3 = lerpV(med_mal, pes, 0.60).add(med.mul(0.0094 * s_calf * k)).add(post.mul(0.0045 * k));
            // Proximal medial shin approaching Pes Anserinus
            const gsv_p4 = lerpV(med_mal, pes, 0.88).add(med.mul(0.0102 * s_calf * k)).add(post.mul(0.0080 * k));
            // Posteromedial knee (flush over Gracilis & Sartorius tendons behind medial epicondyle)
            const gsv_p5 = clampMedial(fem_me.add(med.mul(0.0078 * s_leg * k)).add(post.mul(0.0115 * k)), side, 0.022 * k);
            // Distal medial thigh (gliding flush over Sartorius / VMO medial seam)
            const gsv_p6 = clampMedial(fs[4].add(med.mul(0.0380 * s_leg * k)).add(ant.mul(0.0052 * k)), side, 0.026 * k);
            // Mid anteromedial thigh
            const gsv_p7 = clampMedial(fs[2].add(med.mul(0.0392 * s_leg * k)).add(ant.mul(0.0205 * s_leg * k)), side, 0.028 * k);
            // Upper anteromedial thigh sweeping into Femoral Triangle
            const gsv_p8 = clampMedial(lerpV(fs[1], anc.pubic_crest[si], 0.44).add(ant.mul(0.0252 * s_leg * k)), side, 0.036 * k);
            // Saphenous opening (hiatus) inferolateral to pubic tubercle
            const gsv_p9 = anc.pubic_crest[si].add(lat.mul(0.034 * k)).add(down.mul(0.026 * k)).add(ant.mul(0.0145 * k));

            const gsv_ctrl = [_]Vec3{ gsv_p0, gsv_p1, gsv_p2, gsv_p3, gsv_p4, gsv_p5, gsv_p6, gsv_p7, gsv_p8, gsv_p9 };
            const gsv_nrm = [_]Vec3{ n_med_ant, n_med_ant, n_med_shin, n_med_shin, n_med_post, n_med_post, n_med_shin, n_thigh_am, n_thigh_am, ant };
            const gsv_amp = 0.0020 * k;
            const gsv_freq: f32 = 3.4;
            try emitSmoothVein(scene, surface, .{
                .name = "v_great_saphenous",
                .ctrl = &gsv_ctrl,
                .normals = &gsv_nrm,
                .r_start = vr * 0.64,
                .r_end = vr * 1.16,
                .n_samples = 34,
                .meander_amp = gsv_amp,
                .meander_freq = gsv_freq,
                .phase = asym_p + 0.3,
                .part_mask = leg_torso_m,
                .snap_lift_mm = 1.10,
            });

            // --- C4. Anterior Arch Vein of Leg (Hugs anteromedial tibia cortex tightly -> joins GSV below knee!) ---
            const aav_join = evalTrunkMeanderPoint(&gsv_ctrl, &gsv_nrm, gsv_amp, gsv_freq, asym_p + 0.3, 0.38 + asym_u * 0.4);
            const aav_ctrl = [_]Vec3{
                lerpV(f_mt0, f_mt1, 0.52).add(up.mul(0.0012 * k)),
                anc.ankle_ant[si].add(ant.mul(0.0045 * k)).add(med.mul(0.0040 * k)),
                tc[3].add(ant.mul(0.0042 * k)).add(med.mul(0.0038 * k)),
                tc[2].add(ant.mul(0.0045 * k)).add(med.mul(0.0095 * k)),
                aav_join,
            };
            const aav_nrm = [_]Vec3{ up, ant, n_med_ant, n_med_ant, n_med_shin };
            try emitSmoothVein(scene, surface, .{
                .name = "v_anterior_arch_leg",
                .ctrl = &aav_ctrl,
                .normals = &aav_nrm,
                .r_start = vr * 0.40,
                .r_end = vr * 0.64,
                .n_samples = 18,
                .meander_amp = 0.0016 * k,
                .meander_freq = 2.4,
                .phase = asym_p + 1.7,
                .part_mask = leg_foot_m,
                .snap_lift_mm = 1.0,
            });

            // --- C5. Anterior Accessory Saphenous Vein (anterior thigh tributary -> upper GSV near hiatus!) ---
            const aasv_join = evalTrunkMeanderPoint(&gsv_ctrl, &gsv_nrm, gsv_amp, gsv_freq, asym_p + 0.3, 0.87 - asym_u * 0.4);
            const aasv_ctrl = [_]Vec3{
                pat_med.add(up.mul(0.036 * k)).add(lat.mul(0.012 * k)).add(ant.mul(0.0120 * k)),
                fs[4].add(ant.mul(0.0338 * s_leg * k)).add(med.mul(0.004 * k)),
                fs[2].add(ant.mul(0.0432 * s_leg * k)).add(med.mul(0.013 * k)),
                fs[1].add(ant.mul(0.0385 * s_leg * k)).add(med.mul(0.020 * k)),
                aasv_join,
            };
            const aasv_nrm = [_]Vec3{ ant, ant, ant, n_thigh_am, ant };
            try emitSmoothVein(scene, surface, .{
                .name = "v_anterior_accessory_saphenous",
                .ctrl = &aasv_ctrl,
                .normals = &aasv_nrm,
                .r_start = vr * 0.42,
                .r_end = vr * 0.76,
                .n_samples = 18,
                .meander_amp = 0.0020 * k,
                .meander_freq = 2.2,
                .phase = asym_p + 2.5,
                .start_taper = 0.70,
                .part_mask = leg_torso_m,
                .snap_lift_mm = 1.05,
            });

            // --- C6. SMALL SAPHENOUS VEIN — 1:1 synced to `leg.zig` concave Achilles & Gastrocnemius sural groove! ---
            const ank_mid = lerpV(med_mal, lat_mal, 0.48);
            const ach_waist = Vec3.init(
                lerp(ank_mid.x, calc.x, 0.76),
                ank_mid.y + 0.032 * k,
                lerp(ank_mid.z, calc.z, 0.46),
            );
            const ach_upper = Vec3.init(
                lerp(ank_mid.x, calc.x, 0.68),
                ank_mid.y + 0.072 * k,
                lerp(ank_mid.z, calc.z, 0.55),
            );
            const ach_high = Vec3.init(
                lerp(ank_mid.x, calc.x, 0.56),
                ank_mid.y + 0.125 * k,
                lerp(ank_mid.z, calc.z, 0.72),
            );

            // Midline of twin Gastrocnemius bellies from `leg.zig` — crisply proud along sural cleft!
            const g_lo_mid = lerpV(kn_mid, ach_high, 0.70).add(post.mul((0.0098 + 0.0132 * s_calf) * k));
            const g_peak_mid = lerpV(kn_mid, ach_high, 0.44).add(post.mul((0.0124 + 0.0182 * s_calf) * k));
            const g_hi_mid = lerpV(kn_mid, ach_high, 0.22).add(post.mul((0.0098 + 0.0118 * s_calf) * k));

            const n_lat_post = safeNorm(lat.mul(0.68).add(post.mul(0.73)), post);
            const ssv_p0 = f_lat_marg;
            // Smooth inframalleolar arc gliding cleanly beneath lateral malleolus without cutting ligament!
            const ssv_p0b = lat_mal.add(down.mul(0.0145 * k)).add(lat.mul(0.0062 * k)).add(ant.mul(0.0035 * k));
            // Classic landmark: ~10mm POSTERIOR to lateral malleolus, hugging fibular retinaculum!
            const ssv_p1 = lat_mal.add(post.mul(0.0102 * k)).add(lat.mul(0.0038 * k)).add(down.mul(0.004 * k));
            // Hugs lateral margin of anteriorly-concave Achilles waist FLUSH (zero air gap!)
            const ssv_p2 = ach_waist.add(lat.mul(0.0068 * s_calf * k)).add(post.mul(0.0032 * k));
            // Sweeps smoothly inward onto posterolateral Achilles upper cord
            const ssv_p3 = ach_upper.add(lat.mul(0.0044 * s_calf * k)).add(post.mul(0.0048 * k));
            // Enters midline sural cleft at Gastrocnemius MTJ (`ach_high`)
            const ssv_p4 = ach_high.add(lat.mul(0.0018 * k)).add(post.mul((0.0080 + 0.0044 * s_calf) * k));
            // Glides flush along the sural groove between medial & lateral Gastrocnemius heads!
            const ssv_p5 = g_lo_mid.add(lat.mul(0.0008 * k));
            const ssv_p6 = g_peak_mid;
            const ssv_p7 = g_hi_mid;
            // Popliteal fossa terminal dive into popliteal vein
            const ssv_p8 = kn_mid.add(down.mul(0.012 * k)).add(post.mul(0.0165 * k));

            const ssv_ctrl = [_]Vec3{ ssv_p0, ssv_p0b, ssv_p1, ssv_p2, ssv_p3, ssv_p4, ssv_p5, ssv_p6, ssv_p7, ssv_p8 };
            const ssv_nrm = [_]Vec3{ n_lat_post, lat, n_lat_post, n_lat_post, n_lat_post, post, post, post, post, post };
            const ssv_amp = 0.0016 * k;
            const ssv_freq: f32 = 2.6;
            try emitSmoothVein(scene, surface, .{
                .name = "v_small_saphenous",
                .ctrl = &ssv_ctrl,
                .normals = &ssv_nrm,
                .r_start = vr * 0.52,
                .r_end = vr * 0.86,
                .n_samples = 28,
                .meander_amp = ssv_amp,
                .meander_freq = ssv_freq,
                .phase = asym_p + 1.2,
                .part_mask = leg_foot_m,
                .snap_lift_mm = 1.10,
            });

            // --- C7. GIACOMINI / INTER-SAPHENOUS VEIN (Connects upper SSV -> posteromedial thigh -> GSV!) ---
            const giac_start = evalTrunkMeanderPoint(&ssv_ctrl, &ssv_nrm, ssv_amp, ssv_freq, asym_p + 1.2, 0.86);
            const giac_end = evalTrunkMeanderPoint(&gsv_ctrl, &gsv_nrm, gsv_amp, gsv_freq, asym_p + 0.3, 0.72);
            const n_pm_thigh = safeNorm(med.mul(0.68).add(post.mul(0.73)), post);
            const giac_ctrl = [_]Vec3{
                giac_start,
                kn_mid.add(up.mul(0.032 * k)).add(post.mul(0.0245 * s_leg * k)).add(med.mul(0.016 * k)),
                clampMedial(fs[4].add(post.mul(0.0285 * s_leg * k)).add(med.mul(0.026 * k)), side, 0.026 * k),
                clampMedial(fs[3].add(post.mul(0.0195 * s_leg * k)).add(med.mul(0.039 * s_leg * k)), side, 0.028 * k),
                giac_end,
            };
            const giac_nrm = [_]Vec3{ post, n_pm_thigh, n_pm_thigh, n_med_post, n_med_shin };
            try emitSmoothVein(scene, surface, .{
                .name = "v_giacomini_communicating",
                .ctrl = &giac_ctrl,
                .normals = &giac_nrm,
                .r_start = vr * 0.42,
                .r_end = vr * 0.52,
                .n_samples = 16,
                .meander_amp = 0.0018 * k,
                .meander_freq = 2.0,
                .phase = asym_p + 2.9,
                .part_mask = leg_m,
                .snap_lift_mm = 1.0,
            });
        }
    }
}
