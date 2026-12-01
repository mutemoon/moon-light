//! L2 Myology Module 4: Shoulder, Arm & Hand Musculature (`muscle_arm.zig`).
//! Calibrated against `ref_03_773282198565576727.jpg` & `ref_05` with true 3-pass BVH layer draping:
//!   Pass 1 (Deep): Brachialis (+ lateral wedge), Coracobrachialis, Triceps Medial, FDS.
//!   Pass 2 (Superficial — draped over Pass 1 BVH):
//!      - 3-Part Multipennate Deltoid Cap tapering tightly between biceps, brachialis & triceps
//!      - Compartment-flattened twin Biceps Long/Short + high-peaked Triceps Long/Lateral + Anconeus
//!      - Interlocking packed Forearm Compartments (helically twisted Brachioradialis, ECRL, ECRB,
//!        Pronator Teres, FCR, Palmaris Longus, FCU, Extensor Digitorum + 3 dorsal slips, EDM, ECU, APL/EPB)
//!        with rich proximal bellies & slender bone-hugging wrist tendons + intrinsic hand muscles.
//!   Pass 3 (Coplanar Aponeuroses & Retinacula — draped flush over Pass 2 BVH!):
//!      - Triceps Horseshoe Aponeurosis & Bicipital Aponeurosis draped directly onto real muscle geometry
//!        (zero floating gap on atrophy, zero red breakthrough on hypertrophy!)
//!      - Wrist Flexor/Extensor Retinacula & Palmar Aponeurosis.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;

const DigitChain = struct {
    mc_base: Vec3,
    mc_mid: Vec3,
    mc_head: Vec3,
    p_base: Vec3,
    p_mid: Vec3,
    pip: Vec3,
    m_base: Vec3,
    m_mid: Vec3,
    dip: Vec3,
    d_base: Vec3,
    mc_dors: Vec3,
    p_dors: Vec3,
    m_dors: Vec3,
    d_dors: Vec3,
    r_mc: f32,
    r_p: f32,
};

const HandRig = struct {
    // World-space orthonormal hand axes & stature scales
    h_dist: Vec3,
    h_dors: Vec3,
    h_palm: Vec3,
    h_rad: Vec3,
    h_uln: Vec3,
    hsl: f32,
    hw: f32,
    br: f32,

    // Distal forearm & carpal landmarks (1:1 synced with L1 bones/arm.zig)
    lister_tub: Vec3,
    rad_lat_rim_prox: Vec3,
    rad_lat_rim_dist: Vec3,
    ulna_head_dors: Vec3,
    ulna_sty_dors: Vec3,
    triquetrum_dors: Vec3,
    scaphoid_tub: Vec3,
    trapezium_ridge: Vec3,
    hook_of_hamate: Vec3,
    carpal_tunnel_c: Vec3,
    carpal_dors_arch: Vec3,

    // 6 Dorsal Extensor Retinaculum Compartments (exact pulley waypoints!)
    comp1_apl_epb: Vec3,
    comp2_ecrl_ecrb: Vec3,
    comp3_epl: Vec3,
    comp4_edc_eip: Vec3,
    comp5_edm: Vec3,
    comp6_ecu: Vec3,

    // Thumb chain
    th_base: Vec3,
    th_mc_mid: Vec3,
    th_mcp: Vec3,
    th_p_base: Vec3,
    th_p_mid: Vec3,
    th_ip: Vec3,
    th_d_base: Vec3,
    th_d_mid: Vec3,
    th_dors: Vec3,
    th_palm: Vec3,
    th_p_dors: Vec3,
    th_d_dors: Vec3,
    th_rad: Vec3,
    th_uln: Vec3,

    // Digits 2..5 (0=index, 1=middle, 2=ring, 3=pinky)
    digits: [4]DigitChain,
};

fn buildHandRig(atlas: *const ms.LandmarkAtlas, anc: *const ba.OsteoAnchors, side: f32, si: usize) HandRig {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const br = k * (1.0 + 0.12 * sp.sex) * (1.0 - 0.10 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
    const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
    const b_hd: Bone = if (side > 0) .hand_l else .hand_r;

    const sh = atlas.bind_joints[@intFromEnum(b_ua)];
    const el = atlas.bind_joints[@intFromEnum(b_fa)];
    const wr = atlas.bind_joints[@intFromEnum(b_hd)];

    // Match L1 bones/arm.zig humerus, radius, ulna bind frames 1:1
    const p_hum_prox = sh.add(Vec3.init(-side * (0.002 + 0.005 * sp.stylize_anime) * k, (-0.012 + 0.008 * sp.stylize_anime) * k, -0.002 * k));
    const h_vec = el.sub(p_hum_prox);
    const h_len = @max(ms.vecLen(h_vec), 0.12);
    const hy = h_vec.mul(1.0 / h_len);
    const hz = ms.safeNorm(Vec3.init(0, 0, 1).sub(hy.mul(hy.z)), Vec3.init(0, 0, 1));
    const hx = ms.safeNorm(hz.cross(hy).mul(side), Vec3.init(side, 0, 0));

    const f_vec = wr.sub(el);
    const f_len = @max(ms.vecLen(f_vec), 0.12);
    const fy = f_vec.mul(1.0 / f_len);
    const fz = ms.safeNorm(Vec3.init(0, 0, 1).sub(fy.mul(fy.z)), Vec3.init(0, 0, 1));
    const fx = ms.safeNorm(fz.cross(fy).mul(side), Vec3.init(side, 0, 0));

    // Radius frame for Lister's tubercle & distal radial rim
    const rad_prox_b = el.add(hx.mul(0.0115 * br)).add(hy.mul(0.0116 * k)).add(hz.mul(0.0056 * br));
    const rad_dist_b = wr.add(fx.mul(0.0004 * br)).add(fy.mul(-0.0018 * k)).add(fz.mul(0.0068 * br));
    const r_vec = rad_dist_b.sub(rad_prox_b);
    const r_len = @max(ms.vecLen(r_vec), 0.12);
    const r_uy = r_vec.mul(1.0 / r_len);
    const r_uz = ms.safeNorm(Vec3.init(0, 0, 1).sub(r_uy.mul(r_uy.z)), Vec3.init(0, 0, 1));
    const r_ux = ms.safeNorm(r_uz.cross(r_uy).mul(side), Vec3.init(side, 0, 0));

    const mapRad = struct {
        fn run(at: *const ms.LandmarkAtlas, bone: Bone, orig: Vec3, ux: Vec3, uy: Vec3, uz: Vec3, lp: Vec3) Vec3 {
            return at.pt(bone, orig.add(ux.mul(lp.x)).add(uy.mul(lp.y)).add(uz.mul(lp.z)));
        }
    }.run;

    // Ulna frame for distal ulnar head dorsal face
    const ulna_prox_b = el.add(hx.mul(-0.0062 * br)).add(hy.mul(0.0025 * k)).add(hz.mul(0.0038 * br));
    const ulna_dist_b = wr.add(fx.mul(0.0012 * br)).add(fy.mul(-0.0048 * k)).add(fz.mul(-0.0114 * br));
    const u_vec = ulna_dist_b.sub(ulna_prox_b);
    const u_len = @max(ms.vecLen(u_vec), 0.12);
    const u_uy = u_vec.mul(1.0 / u_len);
    const u_uz = ms.safeNorm(hz.sub(u_uy.mul(hz.dot(u_uy))), Vec3.init(0, 0, 1));
    const u_ux = ms.safeNorm(u_uz.cross(u_uy).mul(side), Vec3.init(side, 0, 0));

    // Hand bind frame (exact mirror of L1 bones/arm.zig lines 1454-1463)
    const h_dist_b = ms.safeNorm(fy.add(Vec3.init(side * 0.14, -0.05, 0.08)), fy);
    const h_dors_b = ms.safeNorm(Vec3.init(0, 0, 1).cross(h_dist_b).mul(side), Vec3.init(side, 0, 0));
    const h_rad_b = ms.safeNorm(h_dist_b.cross(h_dors_b).mul(side), Vec3.init(0, 0, 1));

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
        fn run(at: *const ms.LandmarkAtlas, bone: Bone, orig: Vec3, d: Vec3) Vec3 {
            return ms.safeNorm(at.pt(bone, orig.add(d.mul(0.01))).sub(at.pt(bone, orig)), d);
        }
    }.run;

    const h_dist_w = handDirW(atlas, b_hd, wr, h_dist_b);
    const h_dors_w = handDirW(atlas, b_hd, wr, h_dors_b);
    const h_rad_w = handDirW(atlas, b_hd, wr, h_rad_b);
    const h_palm_w = h_dors_w.mul(-1.0);
    const h_uln_w = h_rad_w.mul(-1.0);

    // Distal forearm & dorsal wrist compartment landmarks
    const lister_tub = mapRad(atlas, b_fa, rad_prox_b, r_ux, r_uy, r_uz, Vec3.init(0.0102 * br, r_len - 0.0080 * k, 0.0024 * br));
    const rad_lat_rim_prox = mapRad(atlas, b_fa, rad_prox_b, r_ux, r_uy, r_uz, Vec3.init(-0.0010 * br, r_len - 0.0155 * k, 0.0138 * br));
    const rad_lat_rim_dist = mapRad(atlas, b_fa, rad_prox_b, r_ux, r_uy, r_uz, Vec3.init(0.0010 * br, r_len + 0.0040 * k, 0.0152 * br));
    const ulna_head_dors = mapRad(atlas, b_fa, ulna_prox_b, u_ux, u_uy, u_uz, Vec3.init(0.0068 * br, u_len - 0.0032 * k, 0.0005 * br));
    const ulna_sty_dors = anc.ulnar_styloid[si];
    const triquetrum_dors = atlas.pt(b_hd, handPtB(wr, h_rad_b, h_dors_b, h_dist_b, -0.0128 * hw, 0.0038 * hw, 0.0096 * hsl));
    const scaphoid_tub = atlas.pt(b_hd, handPtB(wr, h_rad_b, h_dors_b, h_dist_b, 0.0152 * hw, -0.0048 * hw, 0.0112 * hsl));
    const trapezium_ridge = atlas.pt(b_hd, handPtB(wr, h_rad_b, h_dors_b, h_dist_b, 0.0182 * hw, -0.0066 * hw, 0.0205 * hsl));
    const hook_of_hamate = atlas.pt(b_hd, handPtB(wr, h_rad_b, h_dors_b, h_dist_b, -0.0088 * hw, -0.0072 * hw, 0.0212 * hsl));
    const carpal_tunnel_c = atlas.pt(b_hd, handPtB(wr, h_rad_b, h_dors_b, h_dist_b, 0.0025 * hw, -0.0062 * hw, 0.0155 * hsl));
    const carpal_dors_arch = atlas.pt(b_hd, handPtB(wr, h_rad_b, h_dors_b, h_dist_b, 0.0015 * hw, 0.0078 * hw, 0.0095 * hsl));

    // Exact 6 Dorsal Extensor Compartments across distal radius + ulna
    const comp1_apl_epb = mapRad(atlas, b_fa, rad_prox_b, r_ux, r_uy, r_uz, Vec3.init(0.0030 * br, r_len - 0.0020 * k, 0.0162 * br));
    const comp2_ecrl_ecrb = mapRad(atlas, b_fa, rad_prox_b, r_ux, r_uy, r_uz, Vec3.init(0.0096 * br, r_len - 0.0040 * k, 0.0086 * br));
    const comp3_epl = mapRad(atlas, b_fa, rad_prox_b, r_ux, r_uy, r_uz, Vec3.init(0.0102 * br, r_len - 0.0040 * k, -0.0005 * br));
    const comp4_edc_eip = mapRad(atlas, b_fa, rad_prox_b, r_ux, r_uy, r_uz, Vec3.init(0.0098 * br, r_len - 0.0015 * k, -0.0062 * br));
    const comp5_edm = mapRad(atlas, b_fa, ulna_prox_b, u_ux, u_uy, u_uz, Vec3.init(0.0078 * br, u_len + 0.0015 * k, 0.0042 * br));
    const comp6_ecu = mapRad(atlas, b_fa, ulna_prox_b, u_ux, u_uy, u_uz, Vec3.init(0.0068 * br, u_len + 0.0020 * k, -0.0048 * br));

    // Thumb chain (exact mirror of L1 bones/arm.zig lines 1531-1595)
    const th_base_b = handPtB(wr, h_rad_b, h_dors_b, h_dist_b, 0.0190 * hw, (-0.0044 + 0.0035 * sp.stylize_anime) * hw, (0.0228 + 0.012 * sp.stylize_anime) * hsl);
    const th_mc_dir_b = ms.safeNorm(h_rad_b.mul(0.50).add(h_dors_b.mul(-0.34 * curl_k)).add(h_dist_b.mul(0.796)), h_dist_b);
    const th_dors_raw_b = h_dors_b.mul(0.72).add(h_rad_b.mul(0.69));
    const th_dors_b = ms.safeNorm(th_dors_raw_b.sub(th_mc_dir_b.mul(th_dors_raw_b.dot(th_mc_dir_b))), h_dors_b);
    const th_palm_b = th_dors_b.mul(-1.0);
    const th_rad_b = ms.safeNorm(th_mc_dir_b.cross(th_dors_b).mul(side), h_rad_b);

    const l_mc1 = 0.042 * hsl * (1.0 - 0.18 * sp.stylize_anime);
    const th_mcp_b = th_base_b.add(th_mc_dir_b.mul(l_mc1));
    const th_p_dir_b = ms.safeNorm(th_mc_dir_b.mul(0.95).add(th_palm_b.mul(0.20 * curl_k)).add(h_rad_b.mul(-0.14)), th_mc_dir_b);
    const th_p_j0_b = th_mcp_b.add(th_p_dir_b.mul(0.0038 * hsl));
    const th_ip_b = th_p_j0_b.add(th_p_dir_b.mul(0.0275 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
    const th_p_dors_b = ms.safeNorm(th_dors_b.sub(th_p_dir_b.mul(th_dors_b.dot(th_p_dir_b))), th_dors_b);

    const th_d_dir_b = ms.safeNorm(th_p_dir_b.mul(0.95).add(th_palm_b.mul(0.28 * curl_k)), th_p_dir_b);
    const th_d_j0_b = th_ip_b.add(th_d_dir_b.mul(0.0032 * hsl));
    const th_d_end_b = th_d_j0_b.add(th_d_dir_b.mul(0.0195 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
    const th_d_dors_b = ms.safeNorm(th_dors_b.sub(th_d_dir_b.mul(th_dors_b.dot(th_d_dir_b))), th_p_dors_b);

    const th_dors_w = handDirW(atlas, b_hd, th_base_b, th_dors_b);
    const th_p_dors_w = handDirW(atlas, b_hd, th_mcp_b, th_p_dors_b);
    const th_d_dors_w = handDirW(atlas, b_hd, th_ip_b, th_d_dors_b);
    const th_rad_w = handDirW(atlas, b_hd, th_base_b, th_rad_b);

    // Digits 2..5 (exact mirror of L1 bones/arm.zig lines 1620-1767)
    const FSpec = struct {
        mc_base: [3]f32,
        mc_head: [3]f32,
        r_mc: f32,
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
        .{ .mc_base = .{ 0.0092, 0.0006, 0.0258 }, .mc_head = .{ 0.0182, 0.0004, 0.0865 }, .r_mc = 0.0036, .len_p = 0.0365, .len_m = 0.0220, .len_d = 0.0155, .r_p = 0.0033, .splay = 0.07, .flex_mcp = 0.16, .flex_pip = 0.24, .flex_dip = 0.14 },
        .{ .mc_base = .{ -0.0002, 0.0020, 0.0262 }, .mc_head = .{ 0.0042, 0.0024, 0.0888 }, .r_mc = 0.0037, .len_p = 0.0410, .len_m = 0.0255, .len_d = 0.0165, .r_p = 0.0034, .splay = 0.01, .flex_mcp = 0.21, .flex_pip = 0.28, .flex_dip = 0.17 },
        .{ .mc_base = .{ -0.0082, 0.0008, 0.0260 }, .mc_head = .{ -0.0090, 0.0004, 0.0820 }, .r_mc = 0.0034, .len_p = 0.0375, .len_m = 0.0235, .len_d = 0.0160, .r_p = 0.0031, .splay = -0.05, .flex_mcp = 0.26, .flex_pip = 0.33, .flex_dip = 0.20 },
        .{ .mc_base = .{ -0.0150, -0.0014, 0.0252 }, .mc_head = .{ -0.0208, -0.0026, 0.0758 }, .r_mc = 0.0032, .len_p = 0.0295, .len_m = 0.0176, .len_d = 0.0148, .r_p = 0.0028, .splay = -0.11, .flex_mcp = 0.31, .flex_pip = 0.38, .flex_dip = 0.23 },
    };

    const rotPalmar = struct {
        fn run(fwd: Vec3, dors: Vec3, ang: f32) Vec3 {
            return ms.safeNorm(fwd.mul(@cos(ang)).add(dors.mul(-@sin(ang))), fwd);
        }
    }.run;

    var digits: [4]DigitChain = undefined;
    for (fspecs, 0..) |fs, fi| {
        const mc0_b = handPtB(wr, h_rad_b, h_dors_b, h_dist_b, fs.mc_base[0] * hw, fs.mc_base[1] * hw, fs.mc_base[2] * hsl);
        const mc1_b = handPtB(wr, h_rad_b, h_dors_b, h_dist_b, fs.mc_head[0] * hw, fs.mc_head[1] * hw, fs.mc_head[2] * hsl);
        const mc_dir_b = ms.safeNorm(mc1_b.sub(mc0_b), h_dist_b);
        const mc_dors_b = ms.safeNorm(h_dors_b.sub(mc_dir_b.mul(h_dors_b.dot(mc_dir_b))), h_dors_b);
        const mc_mid_b = ms.lerpV(mc0_b, mc1_b, 0.50).add(mc_dors_b.mul(0.0020 * hsl));

        const f_base_dir_b = ms.safeNorm(h_dist_b.add(h_rad_b.mul(fs.splay)), h_dist_b);
        const f_dors0_b = ms.safeNorm(h_dors_b.sub(f_base_dir_b.mul(h_dors_b.dot(f_base_dir_b))), h_dors_b);

        const a1 = fs.flex_mcp * curl_k;
        const p_dir_b = rotPalmar(f_base_dir_b, f_dors0_b, a1);
        const p_dors_b = ms.safeNorm(f_dors0_b.sub(p_dir_b.mul(f_dors0_b.dot(p_dir_b))), f_dors0_b);
        const j_pip_b = mc1_b.add(p_dir_b.mul((fs.len_p + 0.0044) * hsl));
        const p_base_b = mc1_b.add(p_dir_b.mul(0.0060 * hsl));
        const p_mid_b = ms.lerpV(mc1_b, j_pip_b, 0.50);

        const a2 = a1 + fs.flex_pip * curl_k;
        const m_dir_b = rotPalmar(f_base_dir_b, f_dors0_b, a2);
        const m_dors_b = ms.safeNorm(f_dors0_b.sub(m_dir_b.mul(f_dors0_b.dot(m_dir_b))), f_dors0_b);
        const j_dip_b = j_pip_b.add(m_dir_b.mul((fs.len_m + 0.0034) * hsl));
        const m_base_b = j_pip_b.add(m_dir_b.mul(0.0045 * hsl));
        const m_mid_b = ms.lerpV(j_pip_b, j_dip_b, 0.50);

        const a3 = a2 + fs.flex_dip * curl_k;
        const d_dir_b = rotPalmar(f_base_dir_b, f_dors0_b, a3);
        const d_dors_b = ms.safeNorm(f_dors0_b.sub(d_dir_b.mul(f_dors0_b.dot(d_dir_b))), f_dors0_b);
        const d_base_b = j_dip_b.add(d_dir_b.mul(0.0045 * hsl));

        digits[fi] = .{
            .mc_base = atlas.pt(b_hd, mc0_b.add(mc_dir_b.mul(0.0055 * hw))),
            .mc_mid = atlas.pt(b_hd, mc_mid_b),
            .mc_head = atlas.pt(b_hd, mc1_b),
            .p_base = atlas.pt(b_hd, p_base_b),
            .p_mid = atlas.pt(b_hd, p_mid_b),
            .pip = atlas.pt(b_hd, j_pip_b),
            .m_base = atlas.pt(b_hd, m_base_b),
            .m_mid = atlas.pt(b_hd, m_mid_b),
            .dip = atlas.pt(b_hd, j_dip_b),
            .d_base = atlas.pt(b_hd, d_base_b),
            .mc_dors = handDirW(atlas, b_hd, mc0_b, mc_dors_b),
            .p_dors = handDirW(atlas, b_hd, mc1_b, p_dors_b),
            .m_dors = handDirW(atlas, b_hd, j_pip_b, m_dors_b),
            .d_dors = handDirW(atlas, b_hd, j_dip_b, d_dors_b),
            .r_mc = fs.r_mc * hw * hrob,
            .r_p = fs.r_p * hw * hrob,
        };
    }

    return .{
        .h_dist = h_dist_w,
        .h_dors = h_dors_w,
        .h_palm = h_palm_w,
        .h_rad = h_rad_w,
        .h_uln = h_uln_w,
        .hsl = hsl,
        .hw = hw,
        .br = br,
        .lister_tub = lister_tub,
        .rad_lat_rim_prox = rad_lat_rim_prox,
        .rad_lat_rim_dist = rad_lat_rim_dist,
        .ulna_head_dors = ulna_head_dors,
        .ulna_sty_dors = ulna_sty_dors,
        .triquetrum_dors = triquetrum_dors,
        .scaphoid_tub = scaphoid_tub,
        .trapezium_ridge = trapezium_ridge,
        .hook_of_hamate = hook_of_hamate,
        .carpal_tunnel_c = carpal_tunnel_c,
        .carpal_dors_arch = carpal_dors_arch,
        .comp1_apl_epb = comp1_apl_epb,
        .comp2_ecrl_ecrb = comp2_ecrl_ecrb,
        .comp3_epl = comp3_epl,
        .comp4_edc_eip = comp4_edc_eip,
        .comp5_edm = comp5_edm,
        .comp6_ecu = comp6_ecu,
        .th_base = atlas.pt(b_hd, th_base_b.add(th_mc_dir_b.mul(0.005 * hw))),
        .th_mc_mid = atlas.pt(b_hd, ms.lerpV(th_base_b, th_mcp_b, 0.50)),
        .th_mcp = atlas.pt(b_hd, th_mcp_b),
        .th_p_base = atlas.pt(b_hd, th_mcp_b.add(th_p_dir_b.mul(0.0065 * hw))),
        .th_p_mid = atlas.pt(b_hd, ms.lerpV(th_p_j0_b, th_ip_b, 0.50)),
        .th_ip = atlas.pt(b_hd, th_ip_b),
        .th_d_base = atlas.pt(b_hd, th_ip_b.add(th_d_dir_b.mul(0.0052 * hw))),
        .th_d_mid = atlas.pt(b_hd, ms.lerpV(th_d_j0_b, th_d_end_b, 0.45)),
        .th_dors = th_dors_w,
        .th_palm = th_dors_w.mul(-1.0),
        .th_p_dors = th_p_dors_w,
        .th_d_dors = th_d_dors_w,
        .th_rad = th_rad_w,
        .th_uln = th_rad_w.mul(-1.0),
        .digits = digits,
    };
}

/// Emits a 100% pure-collagen pearlescent tendon ribbon / dorsal hood (`extra = 1.0`, `.tendon` material,
/// zero red muscle spots!) along a quadratic trajectory `(p0 -> pm -> p1)` with transverse half-widths `(w0, wm, w1)`.
fn addTendonRibbon(
    mb: *ms.MuscleBuilder,
    name: []const u8,
    p0: Vec3,
    pm: Vec3,
    p1: Vec3,
    lat_dir: Vec3,
    out_hint: Vec3,
    w0: f32,
    wm: f32,
    w1: f32,
    thickness: f32,
    part_mask: u16,
    part0: spec.AnatPart,
    part1: ?spec.AnatPart,
    snap0: bool,
    snap1: bool,
    bone_clearance_mm: f32,
    drape_surface: ?*const ms.LayerSurface,
    drape_clearance_mm: f32,
) !void {
    const ld = ms.safeNorm(lat_dir, Vec3.init(0, 0, 1));
    const orig_c = [_]Vec3{ p0.sub(ld.mul(w0)), p0, p0.add(ld.mul(w0)) };
    const mid_c = [_]Vec3{ pm.sub(ld.mul(wm)), pm, pm.add(ld.mul(wm)) };
    const ins_c = [_]Vec3{ p1.sub(ld.mul(w1)), p1, p1.add(ld.mul(w1)) };
    try mb.addAponeurosisSheet(.{
        .name = name,
        .origin_curve = &orig_c,
        .insert_curve = &ins_c,
        .mid_curve = &mid_c,
        .outward_hint = out_hint,
        .origin_part = part_mask,
        .insert_part = part_mask,
        .wrap_part = part_mask,
        .part0 = part0,
        .part1 = part1,
        .snap_origin = snap0,
        .snap_insert = snap1,
        .origin_outward_mm = 0.20,
        .insert_outward_mm = 0.20,
        .wrap_bone = true,
        .bone_clearance_mm = bone_clearance_mm,
        .thickness = thickness,
        .nu = 4,
        .nv = 12,
        .drape_surface = drape_surface,
        .drape_clearance_mm = drape_clearance_mm,
        .pin_drape_v0 = snap0,
        .pin_drape_v1 = snap1,
        .drape_shrinkwrap = (drape_surface != null),
    });
}

const ArmFrame = struct {
    side: f32,
    si: usize,
    arm_part: spec.AnatPart,
    hand_part: spec.AnatPart,
    arm_mask: u16,
    hand_mask: u16,
    sh_wrap_mask: u16,
    wr_wrap_mask: u16,
    elbow_mid: Vec3,
    wrist_mid: Vec3,
    ua_down: Vec3,
    ua_up: Vec3,
    ua_lat: Vec3,
    ua_med: Vec3,
    ua_ant: Vec3,
    ua_post: Vec3,
    fa_down: Vec3,
    hand_dors: Vec3,
    hand_palm: Vec3,
    hand_rad: Vec3,
    hand_uln: Vec3,
    fa_mid_flex: Vec3,
    fa_mid_ext: Vec3,
    fa_mid_rad: Vec3,
    vol_biceps: f32,
    vol_triceps: f32,
    hand: HandRig,
};

pub fn build(mb: *ms.MuscleBuilder) !void {
    const atlas = mb.atlas;
    const sp = atlas.sp;
    const anc = mb.anchors;
    const k = sp.height / 1.629;
    const torso_mask: u16 = spec.partBit(.torso);

    const bio_deltoid: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.25,
        .tendon_mass_gain = 0.05,
        .sex_gain = 0.18,
        .concave_factor = 0.22,
        .anime_soften = 0.16,
    };
    const bio_upper_arm: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.25,
        .tendon_mass_gain = 0.04,
        .sex_gain = 0.18,
        .concave_factor = 0.16,
        .anime_soften = 0.14,
    };
    const bio_triceps_long: ms.MuscleBioProfile = .{
        .pcsa_gain = 1.25,
        .tendon_mass_gain = 0.04,
        .sex_gain = 0.18,
        .concave_factor = 0.18,
        .ptosis_gain = 0.65,
        .anime_soften = 0.14,
    };
    const bio_forearm: ms.MuscleBioProfile = .{
        .pcsa_gain = 0.88,
        .tendon_mass_gain = 0.04,
        .sex_gain = 0.15,
        .concave_factor = 0.12,
        .anime_soften = 0.18,
    };
    const bio_hand: ms.MuscleBioProfile = .{
        .pcsa_gain = 0.45,
        .tendon_mass_gain = 0.04,
        .sex_gain = 0.10,
        .concave_factor = 0.08,
        .anime_soften = 0.26,
    };

    // Precompute pose-invariant anatomical frames for both arms
    var frames: [2]ArmFrame = undefined;
    for ([2]f32{ 1.0, -1.0 }, 0..) |side, fi| {
        const si = ba.sideIdx(side);
        const arm_part = ba.armPart(side);
        const hand_part = ba.handPart(side);
        const arm_mask = ba.armMask(side);
        const hand_mask = ba.handMask(side);
        const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
        const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
        const b_hd: Bone = if (side > 0) .hand_l else .hand_r;

        const elbow_mid = ms.lerpV(anc.hum_med_epi[si], anc.hum_lat_epi[si], 0.5);
        const wrist_mid = ms.lerpV(anc.radial_styloid[si], anc.ulnar_styloid[si], 0.5);

        const ua_down = ms.safeNorm(elbow_mid.sub(anc.hum_head[si]), Vec3.init(0, -1, 0));
        const ua_up = ua_down.mul(-1.0);
        const lat_raw = anc.hum_lat_epi[si].sub(anc.hum_med_epi[si]);
        const ua_lat = ms.safeNorm(lat_raw.sub(ua_down.mul(lat_raw.dot(ua_down))), Vec3.init(side, 0, 0));
        const ua_med = ua_lat.mul(-1.0);
        const ua_ant = ms.safeNorm(ua_down.cross(ua_lat).mul(side), Vec3.init(0, 0, 1));
        const ua_post = ua_ant.mul(-1.0);

        const fa_down = ms.safeNorm(wrist_mid.sub(elbow_mid), ua_down);
        const dors_raw = anc.carpal_dorsal[si].sub(anc.carpal_volar[si]);
        const hand_dors = ms.safeNorm(dors_raw.sub(fa_down.mul(dors_raw.dot(fa_down))), Vec3.init(side, 0, 0));
        const hand_palm = hand_dors.mul(-1.0);
        const rad_raw = anc.radial_styloid[si].sub(anc.ulnar_styloid[si]);
        const hand_rad = ms.safeNorm(rad_raw.sub(fa_down.mul(rad_raw.dot(fa_down))), Vec3.init(0, 0, 1));
        const hand_uln = hand_rad.mul(-1.0);

        const fa_mid_flex = ms.safeNorm(ua_ant.mul(0.50).add(ua_med.mul(0.50)).add(hand_palm.mul(0.45)), hand_palm);
        const fa_mid_ext = ms.safeNorm(ua_post.mul(0.45).add(ua_lat.mul(0.55)).add(hand_dors.mul(0.50)), hand_dors);
        const fa_mid_rad = ms.safeNorm(ua_lat.mul(0.55).add(ua_ant.mul(0.45)).add(hand_rad.mul(0.50)), hand_rad);

        const sh_bind = atlas.bind_joints[@intFromEnum(b_ua)];
        const el_bind = atlas.bind_joints[@intFromEnum(b_fa)];
        const wr_bind = atlas.bind_joints[@intFromEnum(b_hd)];
        const rad_tub_bind = ms.lerpV(el_bind, wr_bind, 0.14);
        const rad_tub_posed_ref = atlas.pt(b_fa, rad_tub_bind);
        const sh_posed_ref = atlas.pt(b_ua, sh_bind);
        const vol_biceps = ms.computeVolRatio(sh_bind, rad_tub_bind, sh_posed_ref, rad_tub_posed_ref);

        const olec_bind = el_bind.add(Vec3.init(0, -0.012 * k, -0.016 * k));
        const olec_posed_ref = atlas.pt(b_fa, olec_bind);
        const vol_triceps = ms.computeVolRatio(sh_bind, olec_bind, sh_posed_ref, olec_posed_ref);

        frames[fi] = .{
            .side = side,
            .si = si,
            .arm_part = arm_part,
            .hand_part = hand_part,
            .arm_mask = arm_mask,
            .hand_mask = hand_mask,
            .sh_wrap_mask = torso_mask | arm_mask,
            .wr_wrap_mask = arm_mask | hand_mask,
            .elbow_mid = elbow_mid,
            .wrist_mid = wrist_mid,
            .ua_down = ua_down,
            .ua_up = ua_up,
            .ua_lat = ua_lat,
            .ua_med = ua_med,
            .ua_ant = ua_ant,
            .ua_post = ua_post,
            .fa_down = fa_down,
            .hand_dors = hand_dors,
            .hand_palm = hand_palm,
            .hand_rad = hand_rad,
            .hand_uln = hand_uln,
            .fa_mid_flex = fa_mid_flex,
            .fa_mid_ext = fa_mid_ext,
            .fa_mid_rad = fa_mid_rad,
            .vol_biceps = vol_biceps,
            .vol_triceps = vol_triceps,
            .hand = buildHandRig(atlas, anc, side, si),
        };
    }

    // =========================================================================
    // PASS 1 (DEEP LAYER): BRACHIALIS, CORACOBRACHIALIS, TRICEPS MEDIAL, FDS
    // =========================================================================
    for (frames) |f| {
        const si = f.si;
        const h1 = anc.hum_shaft[si][1];
        const h2 = anc.hum_shaft[si][2];
        const h3 = anc.hum_shaft[si][3];
        const h4 = anc.hum_shaft[si][4];
        const rs = anc.radius_shaft[si];
        const us = anc.ulna_shaft[si];
        const cv = anc.carpal_volar[si];
        const hr = f.hand;

        // 1A. Brachialis (Main Anterior-Medial Deep Cushion — fills medial humeral shaft cleanly!)
        {
            const brach_orig = ms.lerpV(h1, h2, 0.34).add(f.ua_ant.mul(0.005 * k)).add(f.ua_med.mul(0.002 * k));
            const brach_wp = [_]Vec3{
                h2.add(f.ua_ant.mul(0.0125 * k)).add(f.ua_med.mul(0.0025 * k)),
                h3.add(f.ua_ant.mul(0.0145 * k)).add(f.ua_med.mul(0.0035 * k)),
                h4.add(f.ua_ant.mul(0.0140 * k)).add(f.ua_med.mul(0.0025 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "brachialis",
                .origin = brach_orig,
                .insert = anc.ulna_coronoid[si],
                .waypoints = &brach_wp,
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.92).add(f.ua_med.mul(0.38)), f.ua_ant),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0086,
                .tendon_r1 = 0.0060,
                .tendon_flat0 = 0.46,
                .tendon_flat1 = 0.48,
                .belly_w = 0.0285,
                .belly_h_out = 0.0135,
                .belly_h_in = 0.0082,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.89,
                .mtj_feather = 0.07,
                .mtj_v_skew = 0.03,
                .peak_t = 0.56,
                .pennation = .fusiform,
                .n_stations = 22,
                .n_radial = 16,
                .color_tone = 0.30,
                .epimysium = 0.14,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_biceps,
            });
        }

        // 1B. Brachialis Lateral Head (sculpts iconic 3-tier Biceps-Brachialis-Triceps lateral profile, `ref_03`!)
        {
            const brl_orig = anc.deltoid_tub[si].add(f.ua_up.mul(0.012 * k)).add(f.ua_lat.mul(0.002 * k));
            const brl_wp = [_]Vec3{
                h2.add(f.ua_lat.mul(0.0138 * k)).add(f.ua_ant.mul(0.0032 * k)),
                h3.add(f.ua_lat.mul(0.0148 * k)).add(f.ua_ant.mul(0.0052 * k)),
                h4.add(f.ua_lat.mul(0.0105 * k)).add(f.ua_ant.mul(0.0105 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "brachialis_lateral",
                .origin = brl_orig,
                .insert = anc.ulna_coronoid[si].add(f.ua_lat.mul(0.004 * k)),
                .waypoints = &brl_wp,
                .outward_hint = ms.safeNorm(f.ua_lat.mul(0.86).add(f.ua_ant.mul(0.50)), f.ua_lat),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0070,
                .tendon_r1 = 0.0048,
                .tendon_flat0 = 0.52,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0172,
                .belly_h_out = 0.0122,
                .belly_h_in = 0.0076,
                .t_mtj0 = 0.03,
                .t_mtj1 = 0.87,
                .mtj_feather = 0.06,
                .peak_t = 0.48,
                .pennation = .fusiform,
                .flatten_left = 0.16,
                .flatten_right = 0.16,
                .n_stations = 20,
                .n_radial = 14,
                .color_tone = 0.36,
                .epimysium = 0.14,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_biceps,
            });
        }

        // 1C. Coracobrachialis (fills proximal-mid medial humeral border cleanly!)
        {
            const cor_wp = [_]Vec3{
                ms.lerpV(anc.coracoid[si], h1, 0.50).add(f.ua_med.mul(0.013 * k)).add(f.ua_ant.mul(0.002 * k)),
                ms.lerpV(h1, h2, 0.52).add(f.ua_med.mul(0.0155 * k)).add(f.ua_ant.mul(0.001 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "coracobrachialis",
                .origin = anc.coracoid[si],
                .insert = ms.lerpV(h2, h3, 0.25).add(f.ua_med.mul(0.008 * k)),
                .waypoints = &cor_wp,
                .outward_hint = ms.safeNorm(f.ua_med.mul(0.84).add(f.ua_ant.mul(0.54)), f.ua_med),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.6,
                .tendon_r0 = 0.0044,
                .tendon_r1 = 0.0046,
                .tendon_flat0 = 0.65,
                .tendon_flat1 = 0.55,
                .belly_w = 0.0138,
                .belly_h_out = 0.0114,
                .belly_h_in = 0.0078,
                .t_mtj0 = 0.10,
                .t_mtj1 = 0.86,
                .peak_t = 0.48,
                .n_stations = 18,
                .n_radial = 12,
                .color_tone = 0.28,
                .epimysium = 0.14,
                .bio = bio_upper_arm,
            });
        }

        // 1D. Triceps Medial Head (broad deep posterior-medial cushion covering medial humeral septum!)
        {
            const tri_med_orig = ms.lerpV(h1, h2, 0.44).add(f.ua_post.mul(0.007 * k)).add(f.ua_med.mul(0.002 * k));
            const tri_med_wp = [_]Vec3{
                h2.add(f.ua_post.mul(0.0112 * k)).add(f.ua_med.mul(0.0030 * k)),
                h3.add(f.ua_post.mul(0.0116 * k)).add(f.ua_med.mul(0.0045 * k)),
                h4.add(f.ua_post.mul(0.0108 * k)).add(f.ua_med.mul(0.0038 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "triceps_medial",
                .origin = tri_med_orig,
                .insert = anc.olecranon[si],
                .waypoints = &tri_med_wp,
                .outward_hint = ms.safeNorm(f.ua_post.mul(0.92).add(f.ua_med.mul(0.38)), f.ua_post),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0086,
                .tendon_r1 = 0.0080,
                .tendon_flat0 = 0.45,
                .tendon_flat1 = 0.40,
                .belly_w = 0.0315,
                .belly_h_out = 0.0108,
                .belly_h_in = 0.0076,
                .t_mtj0 = 0.05,
                .t_mtj1 = 0.91,
                .mtj_feather = 0.08,
                .peak_t = 0.64,
                .n_stations = 20,
                .n_radial = 14,
                .color_tone = 0.30,
                .epimysium = 0.16,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_triceps,
            });
        }

        // 1E. Flexor Digitorum Superficialis (FDS — deep medial forearm cushion hugging distal radius/ulna into carpal tunnel!)
        {
            const fds_wp = [_]Vec3{
                ms.lerpV(us[1], rs[1], 0.46).add(f.hand_palm.mul(0.0112 * k)),
                ms.lerpV(us[2], rs[2], 0.46).add(f.hand_palm.mul(0.0088 * k)),
                ms.lerpV(us[3], rs[3], 0.48).add(f.hand_palm.mul(0.0052 * k)),
                hr.carpal_tunnel_c.add(hr.h_palm.mul(0.0010 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fds",
                .origin = anc.hum_med_epi[si].add(f.ua_down.mul(0.004 * k)),
                .insert = ms.lerpV(cv, hr.digits[1].mc_mid, 0.32),
                .waypoints = &fds_wp,
                .outward_hint = f.hand_palm,
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.3,
                .tendon_r0 = 0.0054,
                .tendon_r1 = 0.0028,
                .tendon_flat0 = 0.55,
                .tendon_flat1 = 0.42,
                .belly_w = 0.0176,
                .belly_h_out = 0.0110,
                .belly_h_in = 0.0074,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.68,
                .peak_t = 0.36,
                .n_stations = 22,
                .n_radial = 14,
                .color_tone = 0.28,
                .epimysium = 0.14,
                .bio = bio_forearm,
            });
        }
    }

    // Snapshot deep arm musculature into fast BVH (~1ms)!
    var arm_deep = try mb.captureLayerSurface();
    defer arm_deep.deinit();

    // =========================================================================
    // PASS 2 (SUPERFICIAL LAYER — DRAPED OVER `arm_deep`):
    //   Multipennate Deltoid Cap, Twin Biceps, High-Peaked Triceps, Compact Packed Forearm, Hand!
    // =========================================================================
    for (frames) |f| {
        const side = f.side;
        const si = f.si;
        const h0 = anc.hum_shaft[si][0];
        const h1 = anc.hum_shaft[si][1];
        const h2 = anc.hum_shaft[si][2];
        const h3 = anc.hum_shaft[si][3];
        const h4 = anc.hum_shaft[si][4];
        const rs = anc.radius_shaft[si];
        const us = anc.ulna_shaft[si];
        const r_sty = anc.radial_styloid[si];
        const hr = f.hand;
        const hw = hr.hw;
        const hsl = hr.hsl;

        // 2. DELTOID — 3-PART SEAMLESS MULTIPENNATE SHOULDER CAP (tight chain-link wedge into arm!)
        {
            const dt = anc.deltoid_tub[si];
            const gt = anc.hum_greater_tub[si];
            const acro = anc.acromion[si];
            const clav_ac = anc.clavicle_curve[si][6];

            // Sharper, tighter teardrop V-convergence into deltoid tuberosity slot between biceps, brachialis & triceps!
            const dt_ant_hi = dt.add(f.ua_ant.mul(0.0082 * k)).add(f.ua_up.mul(0.007 * k));
            const dt_ant = dt.add(f.ua_ant.mul(0.0042 * k)).add(f.ua_up.mul(0.0015 * k));
            const dt_tip = dt.add(f.ua_down.mul(0.012 * k)).add(f.ua_lat.mul(0.0018 * k));
            const dt_post = dt.add(f.ua_post.mul(0.0046 * k)).add(f.ua_up.mul(0.0015 * k));
            const dt_post_hi = dt.add(f.ua_post.mul(0.0085 * k)).add(f.ua_up.mul(0.007 * k));

            const d_ant_orig = [_]Vec3{
                ms.lerpV(anc.clavicle_curve[si][3], anc.clavicle_curve[si][4], 0.42).add(f.ua_ant.mul(0.002 * k)),
                anc.clavicle_curve[si][4].add(f.ua_ant.mul(0.003 * k)),
                anc.clavicle_curve[si][5].add(f.ua_ant.mul(0.003 * k)),
                clav_ac.add(f.ua_ant.mul(0.003 * k)),
                acro.add(f.ua_lat.mul(0.003 * k)).add(f.ua_ant.mul(0.002 * k)),
            };
            const d_ant_ins = [_]Vec3{ dt_ant_hi, dt_ant, dt_tip };
            const d_ant_mid = [_]Vec3{
                ms.lerpV(d_ant_orig[0], dt_ant_hi, 0.48).add(f.ua_ant.mul(0.020 * k)).add(f.ua_lat.mul(0.007 * k)),
                ms.lerpV(d_ant_orig[1], dt_ant_hi, 0.48).add(f.ua_ant.mul(0.021 * k)).add(f.ua_lat.mul(0.013 * k)),
                ms.lerpV(d_ant_orig[2], dt_ant, 0.48).add(f.ua_ant.mul(0.019 * k)).add(f.ua_lat.mul(0.018 * k)),
                ms.lerpV(d_ant_orig[3], dt_ant, 0.48).add(f.ua_ant.mul(0.015 * k)).add(f.ua_lat.mul(0.021 * k)),
                ms.lerpV(d_ant_orig[4], dt_tip, 0.48).add(f.ua_ant.mul(0.009 * k)).add(f.ua_lat.mul(0.022 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "deltoid_anterior",
                .origin_curve = &d_ant_orig,
                .insert_curve = &d_ant_ins,
                .mid_curve = &d_ant_mid,
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.72).add(f.ua_lat.mul(0.66)).add(f.ua_up.mul(0.22)), f.ua_ant),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = .torso,
                .part1 = f.arm_part,
                .bone_clearance_mm = 2.0,
                .thickness_out = 0.0156,
                .thickness_in = 0.0068,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.035,
                .t_mtj1 = 0.93,
                .mtj_feather = 0.06,
                .peak_v = 0.44,
                .fascicle_grooves = 3,
                .nu = 14,
                .nv = 18,
                .color_tone = 0.56,
                .epimysium = 0.14,
                .shader_pennation = 1.0,
                .bio = bio_deltoid,
            });

            const acro_ant = ms.lerpV(anc.clavicle_curve[si][5], clav_ac, 0.65).add(f.ua_lat.mul(0.003 * k));
            const acro_mid = ms.lerpV(acro, anc.scapula_spine[si][3], 0.50).add(f.ua_lat.mul(0.005 * k));
            const acro_post = ms.lerpV(anc.scapula_spine[si][3], anc.scapula_spine[si][2], 0.30).add(f.ua_lat.mul(0.003 * k));
            const d_lat_orig = [_]Vec3{
                acro_ant,
                clav_ac.add(f.ua_lat.mul(0.004 * k)),
                acro.add(f.ua_lat.mul(0.005 * k)),
                acro_mid,
                anc.scapula_spine[si][3].add(f.ua_lat.mul(0.004 * k)),
                acro_post,
            };
            const d_lat_ins = [_]Vec3{ dt_ant, dt_tip, dt_post };
            const d_lat_mid = [_]Vec3{
                gt.add(f.ua_lat.mul(0.019 * k)).add(f.ua_ant.mul(0.019 * k)).add(f.ua_down.mul(0.033 * k)),
                gt.add(f.ua_lat.mul(0.0245 * k)).add(f.ua_ant.mul(0.012 * k)).add(f.ua_down.mul(0.036 * k)),
                gt.add(f.ua_lat.mul(0.0265 * k)).add(f.ua_ant.mul(0.004 * k)).add(f.ua_down.mul(0.038 * k)),
                gt.add(f.ua_lat.mul(0.0265 * k)).add(f.ua_post.mul(0.004 * k)).add(f.ua_down.mul(0.038 * k)),
                gt.add(f.ua_lat.mul(0.0235 * k)).add(f.ua_post.mul(0.013 * k)).add(f.ua_down.mul(0.036 * k)),
                gt.add(f.ua_lat.mul(0.0185 * k)).add(f.ua_post.mul(0.020 * k)).add(f.ua_down.mul(0.033 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "deltoid_lateral",
                .origin_curve = &d_lat_orig,
                .insert_curve = &d_lat_ins,
                .mid_curve = &d_lat_mid,
                .outward_hint = ms.safeNorm(f.ua_lat.mul(0.95).add(f.ua_up.mul(0.24)), f.ua_lat),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = .torso,
                .part1 = f.arm_part,
                .bone_clearance_mm = 2.2,
                .thickness_out = 0.0184,
                .thickness_in = 0.0072,
                .edge_thick = 0.0020,
                .t_mtj0 = 0.04,
                .t_mtj1 = 0.93,
                .mtj_feather = 0.06,
                .mtj1_center_boost = 0.018,
                .peak_v = 0.42,
                .fascicle_grooves = 4,
                .nu = 16,
                .nv = 18,
                .color_tone = 0.62,
                .epimysium = 0.15,
                .shader_pennation = 1.0, // multipennate interlocking septa (`ref_03`)!
                .bio = bio_deltoid,
            });

            const d_post_orig = [_]Vec3{
                ms.lerpV(acro, anc.scapula_spine[si][3], 0.55).add(f.ua_post.mul(0.002 * k)),
                anc.scapula_spine[si][3].add(f.ua_down.mul(0.002 * k)),
                anc.scapula_spine[si][2].add(f.ua_down.mul(0.003 * k)),
                anc.scapula_spine[si][1].add(f.ua_down.mul(0.004 * k)),
                ms.lerpV(anc.scapula_spine[si][0], anc.scapula_spine[si][1], 0.35).add(f.ua_down.mul(0.004 * k)),
            };
            const d_post_ins = [_]Vec3{ dt_tip, dt_post, dt_post_hi };
            const d_post_mid = [_]Vec3{
                ms.lerpV(d_post_orig[0], dt_tip, 0.48).add(f.ua_post.mul(0.010 * k)).add(f.ua_lat.mul(0.022 * k)),
                ms.lerpV(d_post_orig[1], dt_post, 0.48).add(f.ua_post.mul(0.016 * k)).add(f.ua_lat.mul(0.020 * k)),
                ms.lerpV(d_post_orig[2], dt_post, 0.48).add(f.ua_post.mul(0.020 * k)).add(f.ua_lat.mul(0.016 * k)),
                ms.lerpV(d_post_orig[3], dt_post_hi, 0.48).add(f.ua_post.mul(0.021 * k)).add(f.ua_lat.mul(0.010 * k)),
                ms.lerpV(d_post_orig[4], dt_post_hi, 0.48).add(f.ua_post.mul(0.018 * k)).add(f.ua_lat.mul(0.005 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "deltoid_posterior",
                .origin_curve = &d_post_orig,
                .insert_curve = &d_post_ins,
                .mid_curve = &d_post_mid,
                .outward_hint = ms.safeNorm(f.ua_post.mul(0.72).add(f.ua_lat.mul(0.66)).add(f.ua_up.mul(0.18)), f.ua_post),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = .torso,
                .part1 = f.arm_part,
                .bone_clearance_mm = 2.0,
                .thickness_out = 0.0156,
                .thickness_in = 0.0068,
                .edge_thick = 0.0018,
                .t_mtj0 = 0.04,
                .t_mtj1 = 0.93,
                .mtj_feather = 0.06,
                .peak_v = 0.45,
                .fascicle_grooves = 3,
                .nu = 14,
                .nv = 18,
                .color_tone = 0.52,
                .epimysium = 0.14,
                .shader_pennation = 1.0,
                .bio = bio_deltoid,
            });
        }

        // 3. BICEPS BRACHII (Compartment-Flattened Twin Heads diving cleanly into cubital fossa!)
        {
            const flat_seam: f32 = 0.28;
            const bi_long_wp = [_]Vec3{
                anc.bicipital_groove[si].add(f.ua_ant.mul(0.004 * k)),
                h1.add(f.ua_ant.mul(0.022 * k)).add(f.ua_lat.mul(0.0090 * k)),
                h2.add(f.ua_ant.mul(0.025 * k)).add(f.ua_lat.mul(0.0092 * k)),
                h3.add(f.ua_ant.mul(0.022 * k)).add(f.ua_lat.mul(0.0046 * k)),
                ms.lerpV(f.elbow_mid, anc.radial_tub[si], 0.28).add(f.ua_ant.mul(0.0096 * k)).add(f.ua_lat.mul(0.0008 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "biceps_long",
                .origin = anc.glenoid_sup[si],
                .insert = anc.radial_tub[si],
                .waypoints = &bi_long_wp,
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.90).add(f.ua_lat.mul(0.40)), f.ua_ant),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.7,
                .tendon_r0 = 0.0034,
                .tendon_r1 = 0.0035,
                .tendon_flat0 = 0.78,
                .tendon_flat1 = 0.48,
                .belly_w = 0.0168,
                .belly_h_out = 0.0176,
                .belly_h_in = 0.0102,
                .t_mtj0 = 0.21,
                .t_mtj1 = 0.80,
                .mtj_feather = 0.11,
                .mtj_v_skew = 0.05,
                .peak_t = 0.52,
                .pennation = .fusiform,
                .flatten_left = if (side < 0.0) flat_seam else 0.0,
                .flatten_right = if (side > 0.0) flat_seam else 0.0,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.64,
                .epimysium = 0.12,
                .drape_surface = &arm_deep,
                .drape_clearance_mm = 0.85,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_biceps,
                .record_tendon = .biceps_distal,
            });

            const bi_short_wp = [_]Vec3{
                ms.lerpV(anc.coracoid[si], h1, 0.52).add(f.ua_ant.mul(0.0155 * k)).add(f.ua_med.mul(0.0115 * k)),
                h2.add(f.ua_ant.mul(0.0245 * k)).add(f.ua_med.mul(0.0085 * k)),
                h3.add(f.ua_ant.mul(0.0218 * k)).add(f.ua_med.mul(0.0044 * k)),
                ms.lerpV(f.elbow_mid, anc.radial_tub[si], 0.28).add(f.ua_ant.mul(0.0094 * k)).add(f.ua_med.mul(0.0006 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "biceps_short",
                .origin = anc.coracoid[si],
                .insert = anc.radial_tub[si],
                .waypoints = &bi_short_wp,
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.90).add(f.ua_med.mul(0.38)), f.ua_ant),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.7,
                .tendon_r0 = 0.0040,
                .tendon_r1 = 0.0033,
                .tendon_flat0 = 0.68,
                .tendon_flat1 = 0.48,
                .belly_w = 0.0166,
                .belly_h_out = 0.0172,
                .belly_h_in = 0.0102,
                .t_mtj0 = 0.14,
                .t_mtj1 = 0.80,
                .mtj_feather = 0.11,
                .mtj_v_skew = 0.04,
                .peak_t = 0.50,
                .pennation = .fusiform,
                .flatten_left = if (side > 0.0) flat_seam else 0.0,
                .flatten_right = if (side < 0.0) flat_seam else 0.0,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.58,
                .epimysium = 0.12,
                .drape_surface = &arm_deep,
                .drape_clearance_mm = 0.85,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_biceps,
            });
        }

        // 4. SUPERFICIAL TRICEPS HEADS & TRIANGULAR SHEET ANCONEUS
        {
            const tri_long_wp = [_]Vec3{
                h1.add(f.ua_post.mul(0.0195 * k)).add(f.ua_med.mul(0.0115 * k)),
                h2.add(f.ua_post.mul(0.0215 * k)).add(f.ua_med.mul(0.0105 * k)),
                h3.add(f.ua_post.mul(0.0125 * k)).add(f.ua_med.mul(0.0068 * k)),
                h4.add(f.ua_post.mul(0.0085 * k)).add(f.ua_med.mul(0.0022 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "triceps_long",
                .origin = anc.glenoid_inf[si],
                .insert = anc.olecranon[si],
                .waypoints = &tri_long_wp,
                .outward_hint = ms.safeNorm(f.ua_post.mul(0.86).add(f.ua_med.mul(0.50)), f.ua_post),
                .origin_part = torso_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.sh_wrap_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.8,
                .tendon_r0 = 0.0054,
                .tendon_r1 = 0.0064,
                .tendon_flat0 = 0.60,
                .tendon_flat1 = 0.38,
                .belly_w = 0.0188,
                .belly_h_out = 0.0184,
                .belly_h_in = 0.0108,
                .t_mtj0 = 0.12,
                .t_mtj1 = 0.60,
                .mtj_feather = 0.13,
                .mtj_v_skew = 0.08,
                .peak_t = 0.44,
                .pennation = .fusiform,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.46,
                .epimysium = 0.16,
                .drape_surface = &arm_deep,
                .drape_clearance_mm = 0.85,
                .bio = bio_triceps_long,
                .vol_ratio = f.vol_triceps,
            });

            const tri_lat_wp = [_]Vec3{
                h1.add(f.ua_post.mul(0.0185 * k)).add(f.ua_lat.mul(0.0165 * k)),
                h2.add(f.ua_post.mul(0.0208 * k)).add(f.ua_lat.mul(0.0132 * k)),
                h3.add(f.ua_post.mul(0.0120 * k)).add(f.ua_lat.mul(0.0068 * k)),
                h4.add(f.ua_post.mul(0.0085 * k)).add(f.ua_lat.mul(0.0020 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "triceps_lateral",
                .origin = h0.add(f.ua_post.mul(0.008 * k)).add(f.ua_lat.mul(0.006 * k)),
                .insert = anc.olecranon[si],
                .waypoints = &tri_lat_wp,
                .outward_hint = ms.safeNorm(f.ua_post.mul(0.75).add(f.ua_lat.mul(0.66)), f.ua_post),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.8,
                .tendon_r0 = 0.0056,
                .tendon_r1 = 0.0062,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.38,
                .belly_w = 0.0190,
                .belly_h_out = 0.0182,
                .belly_h_in = 0.0104,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.56,
                .mtj_feather = 0.13,
                .mtj_v_skew = 0.09,
                .peak_t = 0.35,
                .pennation = .unipennate,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.56,
                .epimysium = 0.16,
                .drape_surface = &arm_deep,
                .drape_clearance_mm = 0.85,
                .bio = bio_upper_arm,
                .vol_ratio = f.vol_triceps,
            });

            // Triangular fan-shaped Anconeus smoothly bridging lateral epicondyle to olecranon & proximal ulna crest!
            const anc_orig = [_]Vec3{
                anc.hum_lat_epi[si].add(f.ua_post.mul(0.004 * k)).add(f.ua_up.mul(0.003 * k)),
                anc.hum_lat_epi[si].add(f.ua_post.mul(0.005 * k)),
                anc.hum_lat_epi[si].add(f.ua_post.mul(0.004 * k)).add(f.ua_down.mul(0.004 * k)),
            };
            const anc_ins = [_]Vec3{
                anc.olecranon[si].add(f.ua_lat.mul(0.006 * k)).add(f.ua_down.mul(0.006 * k)),
                us[0].add(f.ua_post.mul(0.004 * k)).add(f.ua_down.mul(0.012 * k)),
                ms.lerpV(us[0], us[1], 0.42).add(f.ua_post.mul(0.003 * k)),
                ms.lerpV(us[0], us[1], 0.72).add(f.ua_post.mul(0.002 * k)),
            };
            try mb.addMuscleSheet(.{
                .name = "anconeus",
                .origin_curve = &anc_orig,
                .insert_curve = &anc_ins,
                .mid_bias = f.ua_post.mul(0.0042 * k).add(f.ua_lat.mul(0.0032 * k)),
                .outward_hint = ms.safeNorm(f.ua_post.mul(0.84).add(f.ua_lat.mul(0.54)), f.ua_post),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.4,
                .thickness_out = 0.0068,
                .thickness_in = 0.0038,
                .edge_thick = 0.0014,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.91,
                .mtj_feather = 0.08,
                .peak_v = 0.48,
                .fascicle_grooves = 2,
                .nu = 8,
                .nv = 10,
                .color_tone = 0.50,
                .epimysium = 0.14,
                .bio = bio_forearm,
            });
        }

        // 5. PACKED SUPERFICIAL FOREARM COMPARTMENTS (Seamless chain-link elbow + snug distal wrist + 6-compartment pulleys!)
        {
            // Brachioradialis (smooth supracondylar emerge — zero jutting ear above elbow, snug to distal radius!)
            const br_wp = [_]Vec3{
                anc.hum_lat_epi[si].add(f.ua_lat.mul(0.0056 * k)).add(f.ua_ant.mul(0.0086 * k)).add(f.ua_down.mul(0.006 * k)),
                rs[1].add(f.fa_mid_rad.mul(0.0144 * k)).add(f.hand_dors.mul(0.0024 * k)),
                rs[2].add(f.hand_rad.mul(0.0098 * k)).add(f.hand_dors.mul(0.0028 * k)),
                rs[3].add(f.hand_rad.mul(0.0054 * k)).add(f.hand_dors.mul(0.0014 * k)),
                rs[4].add(f.hand_rad.mul(0.0036 * k)).add(f.hand_dors.mul(0.0008 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "brachioradialis",
                .origin = anc.hum_lat_supra[si].add(f.ua_up.mul(0.002 * k)),
                .insert = r_sty.add(f.fa_down.mul(-0.008 * k)),
                .waypoints = &br_wp,
                .outward_hint = f.fa_mid_rad,
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.4,
                .tendon_r0 = 0.0044,
                .tendon_r1 = 0.0020,
                .tendon_flat0 = 0.50,
                .tendon_flat1 = 0.48,
                .belly_w = 0.0162,
                .belly_h_out = 0.0144,
                .belly_h_in = 0.0078,
                .t_mtj0 = 0.06,
                .t_mtj1 = 0.56,
                .mtj_feather = 0.11,
                .mtj_v_skew = 0.05,
                .peak_t = 0.35,
                .pennation = .fusiform,
                .flatten_left = 0.24,
                .flatten_right = 0.24,
                .twist_deg = side * 28.0,
                .n_stations = 24,
                .n_radial = 16,
                .color_tone = 0.66,
                .epimysium = 0.14,
                .bio = bio_forearm,
            });

            // ECRL — Dorsal Compartment 2 (radial to Lister's tubercle -> dorsal base of MC2!)
            const ecrl_orig = ms.lerpV(anc.hum_lat_supra[si], anc.hum_lat_epi[si], 0.52);
            const ecrl_ins = hr.digits[0].mc_base.add(hr.h_dors.mul(0.0032 * hw)).add(hr.h_rad.mul(0.0014 * hw));
            const ecrl_wp = [_]Vec3{
                anc.hum_lat_epi[si].add(f.ua_lat.mul(0.0108 * k)).add(f.ua_ant.mul(0.0032 * k)),
                rs[1].add(f.hand_dors.mul(0.0124 * k)).add(f.hand_rad.mul(0.0078 * k)),
                rs[3].add(f.hand_dors.mul(0.0056 * k)).add(f.hand_rad.mul(0.0048 * k)),
                rs[4].add(f.hand_dors.mul(0.0034 * k)).add(f.hand_rad.mul(0.0034 * k)),
                hr.comp2_ecrl_ecrb.add(hr.h_rad.mul(0.0018 * hw)).add(hr.h_dors.mul(0.0006 * hw)),
            };
            try mb.addSculptedMuscle(.{
                .name = "ecrl",
                .origin = ecrl_orig,
                .insert = ecrl_ins,
                .waypoints = &ecrl_wp,
                .outward_hint = ms.safeNorm(f.hand_dors.mul(0.75).add(f.hand_rad.mul(0.65)), f.hand_dors),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.2,
                .tendon_r0 = 0.0046,
                .tendon_r1 = 0.0017,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.46,
                .belly_w = 0.0130,
                .belly_h_out = 0.0114,
                .belly_h_in = 0.0068,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.52,
                .mtj_v_skew = 0.05,
                .peak_t = 0.30,
                .flatten_left = 0.28,
                .flatten_right = 0.28,
                .n_stations = 24,
                .n_radial = 14,
                .color_tone = 0.56,
                .epimysium = 0.16,
                .bio = bio_forearm,
            });

            // ECRB — Dorsal Compartment 2 (just ulnar to ECRL -> dorsal base of MC3!)
            const ecrb_ins = hr.digits[1].mc_base.add(hr.h_dors.mul(0.0034 * hw)).add(hr.h_rad.mul(0.0010 * hw));
            const ecrb_wp = [_]Vec3{
                rs[0].add(f.hand_dors.mul(0.0116 * k)).add(f.hand_rad.mul(0.0028 * k)),
                rs[1].add(f.hand_dors.mul(0.0128 * k)).add(f.hand_rad.mul(0.0036 * k)),
                rs[3].add(f.hand_dors.mul(0.0056 * k)).add(f.hand_rad.mul(0.0020 * k)),
                rs[4].add(f.hand_dors.mul(0.0032 * k)).add(f.hand_rad.mul(0.0012 * k)),
                hr.comp2_ecrl_ecrb.add(hr.h_uln.mul(0.0016 * hw)).add(hr.h_dors.mul(0.0006 * hw)),
            };
            try mb.addSculptedMuscle(.{
                .name = "ecrb",
                .origin = anc.hum_lat_epi[si],
                .insert = ecrb_ins,
                .waypoints = &ecrb_wp,
                .outward_hint = ms.safeNorm(f.hand_dors.mul(0.90).add(f.hand_rad.mul(0.42)), f.hand_dors),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.2,
                .tendon_r0 = 0.0044,
                .tendon_r1 = 0.0017,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.44,
                .belly_w = 0.0122,
                .belly_h_out = 0.0106,
                .belly_h_in = 0.0064,
                .t_mtj0 = 0.09,
                .t_mtj1 = 0.55,
                .peak_t = 0.30,
                .flatten_left = 0.28,
                .flatten_right = 0.28,
                .n_stations = 24,
                .n_radial = 14,
                .color_tone = 0.48,
                .epimysium = 0.16,
                .bio = bio_forearm,
            });

            // Pronator Teres (snug cubital border)
            const pt_wp = [_]Vec3{
                ms.lerpV(anc.hum_med_epi[si], rs[1], 0.44).add(f.ua_ant.mul(0.0124 * k)).add(f.hand_palm.mul(0.0026 * k)),
                ms.lerpV(rs[1], rs[2], 0.40).add(f.hand_rad.mul(0.0088 * k)).add(f.hand_palm.mul(0.0034 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "pronator_teres",
                .origin = anc.hum_med_epi[si].add(f.ua_ant.mul(0.0035 * k)).add(f.ua_up.mul(0.0025 * k)),
                .insert = rs[2],
                .waypoints = &pt_wp,
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.75).add(f.hand_palm.mul(0.66)), f.ua_ant),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .bone_clearance_mm = 1.5,
                .tendon_r0 = 0.0052,
                .tendon_r1 = 0.0036,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.50,
                .belly_w = 0.0162,
                .belly_h_out = 0.0124,
                .belly_h_in = 0.0078,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.84,
                .peak_t = 0.42,
                .flatten_left = 0.24,
                .flatten_right = 0.24,
                .n_stations = 18,
                .n_radial = 14,
                .color_tone = 0.60,
                .epimysium = 0.14,
                .bio = bio_forearm,
            });

            // FCR (tendon-audited `.wrist_flexor` — hugs distal radius `rs[4]` & scaphoid tunnel, ZERO bowstringing!)
            const fcr_wp = [_]Vec3{
                ms.lerpV(anc.hum_med_epi[si], rs[1], 0.35).add(f.fa_mid_flex.mul(0.0130 * k)).add(f.hand_rad.mul(0.0035 * k)),
                ms.lerpV(us[1], rs[1], 0.62).add(f.hand_palm.mul(0.0124 * k)).add(f.hand_rad.mul(0.0044 * k)),
                ms.lerpV(us[3], rs[3], 0.72).add(f.hand_palm.mul(0.0040 * k)).add(f.hand_rad.mul(0.0046 * k)),
                ms.lerpV(us[4], rs[4], 0.78).add(f.hand_palm.mul(0.0022 * k)).add(f.hand_rad.mul(0.0030 * k)),
                hr.scaphoid_tub.add(hr.h_palm.mul(0.0008 * hw)).add(hr.h_uln.mul(0.0020 * hw)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fcr",
                .origin = anc.hum_med_epi[si],
                .insert = hr.digits[0].mc_base.add(hr.h_palm.mul(0.0036 * hw)),
                .waypoints = &fcr_wp,
                .outward_hint = ms.safeNorm(f.hand_palm.mul(0.84).add(f.hand_rad.mul(0.54)), f.hand_palm),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.2,
                .tendon_r0 = 0.0044,
                .tendon_r1 = 0.0020,
                .tendon_flat0 = 0.60,
                .tendon_flat1 = 0.54,
                .belly_w = 0.0134,
                .belly_h_out = 0.0114,
                .belly_h_in = 0.0068,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.55,
                .mtj_feather = 0.10,
                .mtj_v_skew = 0.05,
                .peak_t = 0.30,
                .pennation = .fusiform,
                .flatten_left = 0.28,
                .flatten_right = 0.28,
                .n_stations = 24,
                .n_radial = 14,
                .color_tone = 0.52,
                .epimysium = 0.18,
                .drape_surface = &arm_deep,
                .drape_clearance_mm = 0.60,
                .bio = bio_forearm,
                .record_tendon = .wrist_flexor,
            });

            // Palmaris Longus (hugs distal forearm `us[4]/rs[4]` straight into carpal tunnel apex — ZERO floating!)
            const pl_ins = hr.carpal_tunnel_c.add(hr.h_dist.mul(0.005 * hsl)).add(hr.h_palm.mul(0.0014 * hw));
            const pl_wp = [_]Vec3{
                ms.lerpV(us[1], rs[1], 0.48).add(f.hand_palm.mul(0.0138 * k)).add(f.hand_rad.mul(0.001 * k)),
                ms.lerpV(us[2], rs[2], 0.50).add(f.hand_palm.mul(0.0094 * k)),
                ms.lerpV(us[3], rs[3], 0.52).add(f.hand_palm.mul(0.0042 * k)),
                ms.lerpV(us[4], rs[4], 0.52).add(f.hand_palm.mul(0.0024 * k)),
                hr.carpal_tunnel_c.add(hr.h_palm.mul(0.0018 * hw)),
            };
            try mb.addSculptedMuscle(.{
                .name = "palmaris_longus",
                .origin = anc.hum_med_epi[si],
                .insert = pl_ins,
                .waypoints = &pl_wp,
                .outward_hint = f.hand_palm,
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.3,
                .tendon_r0 = 0.0036,
                .tendon_r1 = 0.0017,
                .tendon_flat0 = 0.60,
                .tendon_flat1 = 0.46,
                .belly_w = 0.0094,
                .belly_h_out = 0.0082,
                .belly_h_in = 0.0052,
                .t_mtj0 = 0.08,
                .t_mtj1 = 0.46,
                .mtj_feather = 0.10,
                .peak_t = 0.28,
                .flatten_left = 0.22,
                .flatten_right = 0.22,
                .n_stations = 24,
                .n_radial = 12,
                .color_tone = 0.62,
                .epimysium = 0.20,
                .drape_surface = &arm_deep,
                .drape_clearance_mm = 0.60,
                .bio = bio_forearm,
            });

            // FCU (hugs distal ulnar palmar cortex tightly — compensates ulna_shaft's -6.5mm ulnar offset, ZERO bowstringing!)
            const fcu_wp = [_]Vec3{
                us[0].add(f.hand_palm.mul(0.0102 * k)).add(f.hand_uln.mul(0.0052 * k)),
                us[1].add(f.hand_palm.mul(0.0124 * k)).add(f.hand_uln.mul(0.0046 * k)),
                us[2].add(f.hand_palm.mul(0.0088 * k)).add(f.hand_uln.mul(0.0012 * k)),
                us[3].add(f.hand_palm.mul(0.0032 * k)).add(f.hand_rad.mul(0.0038 * k)),
                us[4].add(f.hand_palm.mul(0.0022 * k)).add(f.hand_rad.mul(0.0044 * k)),
            };
            try mb.addSculptedMuscle(.{
                .name = "fcu",
                .origin = anc.hum_med_epi[si].add(f.ua_post.mul(0.003 * k)),
                .insert = anc.pisiform[si],
                .waypoints = &fcu_wp,
                .outward_hint = ms.safeNorm(f.hand_palm.mul(0.78).add(f.hand_uln.mul(0.62)), f.hand_palm),
                .origin_part = f.arm_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.arm_part,
                .part1 = f.hand_part,
                .bone_clearance_mm = 1.2,
                .tendon_r0 = 0.0056,
                .tendon_r1 = 0.0021,
                .tendon_flat0 = 0.56,
                .tendon_flat1 = 0.56,
                .belly_w = 0.0160,
                .belly_h_out = 0.0130,
                .belly_h_in = 0.0078,
                .t_mtj0 = 0.07,
                .t_mtj1 = 0.72,
                .mtj_v_skew = 0.05,
                .peak_t = 0.34,
                .flatten_left = 0.26,
                .flatten_right = 0.26,
                .n_stations = 26,
                .n_radial = 14,
                .color_tone = 0.44,
                .epimysium = 0.16,
                .bio = bio_forearm,
            });

            // -----------------------------------------------------------------
            // DORSAL COMPARTMENT 4: EXTENSOR DIGITORUM COMMUNIS (4 slips!) + EIP
            // Compactly bunched through Comp 4 under extensor retinaculum, then
            // cleanly fanning as crisp separate white cords along MC2..MC5 to MCP!
            // -----------------------------------------------------------------
            // 5A. EDC Middle (Main Belly -> Comp 4 -> Middle MCP dorsal hood)
            {
                const d1 = hr.digits[1];
                const ed_mid_wp = [_]Vec3{
                    ms.lerpV(rs[1], us[1], 0.46).add(f.fa_mid_ext.mul(0.0146 * k)),
                    ms.lerpV(rs[2], us[2], 0.46).add(f.hand_dors.mul(0.0114 * k)),
                    ms.lerpV(rs[3], us[3], 0.46).add(f.hand_dors.mul(0.0056 * k)),
                    hr.comp4_edc_eip.add(hr.h_rad.mul(0.0008 * hw)),
                    d1.mc_mid.add(d1.mc_dors.mul(d1.r_mc + 0.0012 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "extensor_digitorum_main",
                    .origin = anc.hum_lat_epi[si],
                    .insert = d1.mc_head.add(d1.mc_dors.mul(d1.r_mc * 1.45)),
                    .waypoints = &ed_mid_wp,
                    .outward_hint = f.hand_dors,
                    .origin_part = f.arm_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.wr_wrap_mask,
                    .part0 = f.arm_part,
                    .part1 = f.hand_part,
                    .bone_clearance_mm = 1.1,
                    .tendon_r0 = 0.0050,
                    .tendon_r1 = 0.0018,
                    .tendon_flat0 = 0.56,
                    .tendon_flat1 = 0.46,
                    .belly_w = 0.0154,
                    .belly_h_out = 0.0126,
                    .belly_h_in = 0.0072,
                    .t_mtj0 = 0.07,
                    .t_mtj1 = 0.48,
                    .mtj_feather = 0.10,
                    .mtj_v_skew = 0.05,
                    .peak_t = 0.30,
                    .pennation = .bipennate,
                    .lobe_grooves = 2,
                    .flatten_left = 0.26,
                    .flatten_right = 0.26,
                    .n_stations = 28,
                    .n_radial = 16,
                    .color_tone = 0.54,
                    .epimysium = 0.16,
                    .bio = bio_forearm,
                });
            }

            // 5B. EDC Index slip (radial edge of Comp 4 -> fans cleanly to Index MCP!)
            {
                const d0 = hr.digits[0];
                const ed_idx_wp = [_]Vec3{
                    ms.lerpV(rs[1], us[1], 0.36).add(f.hand_dors.mul(0.0130 * k)).add(f.hand_rad.mul(0.0034 * k)),
                    ms.lerpV(rs[3], us[3], 0.38).add(f.hand_dors.mul(0.0054 * k)).add(f.hand_rad.mul(0.0020 * k)),
                    hr.comp4_edc_eip.add(hr.h_rad.mul(0.0032 * hw)),
                    d0.mc_mid.add(d0.mc_dors.mul(d0.r_mc + 0.0012 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "extensor_digitorum_index",
                    .origin = anc.hum_lat_epi[si],
                    .insert = d0.mc_head.add(d0.mc_dors.mul(d0.r_mc * 1.45)),
                    .waypoints = &ed_idx_wp,
                    .outward_hint = ms.safeNorm(f.hand_dors.mul(0.92).add(f.hand_rad.mul(0.38)), f.hand_dors),
                    .origin_part = f.arm_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.wr_wrap_mask,
                    .part0 = f.arm_part,
                    .part1 = f.hand_part,
                    .bone_clearance_mm = 1.1,
                    .tendon_r0 = 0.0030,
                    .tendon_r1 = 0.0017,
                    .tendon_flat0 = 0.55,
                    .tendon_flat1 = 0.44,
                    .belly_w = 0.0072,
                    .belly_h_out = 0.0062,
                    .belly_h_in = 0.0044,
                    .t_mtj0 = 0.10,
                    .t_mtj1 = 0.45,
                    .peak_t = 0.30,
                    .n_stations = 26,
                    .n_radial = 10,
                    .color_tone = 0.58,
                    .epimysium = 0.16,
                    .bio = bio_forearm,
                });
            }

            // 5C. EDC Ring slip (ulnar side of Comp 4 -> fans cleanly to Ring MCP!)
            {
                const d2 = hr.digits[2];
                const ed_ring_wp = [_]Vec3{
                    ms.lerpV(rs[1], us[1], 0.56).add(f.hand_dors.mul(0.0130 * k)).add(f.hand_uln.mul(0.0034 * k)),
                    ms.lerpV(rs[3], us[3], 0.54).add(f.hand_dors.mul(0.0054 * k)).add(f.hand_uln.mul(0.0018 * k)),
                    hr.comp4_edc_eip.add(hr.h_uln.mul(0.0020 * hw)),
                    d2.mc_mid.add(d2.mc_dors.mul(d2.r_mc + 0.0012 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "extensor_digitorum_ring",
                    .origin = anc.hum_lat_epi[si],
                    .insert = d2.mc_head.add(d2.mc_dors.mul(d2.r_mc * 1.45)),
                    .waypoints = &ed_ring_wp,
                    .outward_hint = ms.safeNorm(f.hand_dors.mul(0.92).add(f.hand_uln.mul(0.38)), f.hand_dors),
                    .origin_part = f.arm_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.wr_wrap_mask,
                    .part0 = f.arm_part,
                    .part1 = f.hand_part,
                    .bone_clearance_mm = 1.1,
                    .tendon_r0 = 0.0030,
                    .tendon_r1 = 0.0017,
                    .tendon_flat0 = 0.55,
                    .tendon_flat1 = 0.44,
                    .belly_w = 0.0072,
                    .belly_h_out = 0.0062,
                    .belly_h_in = 0.0044,
                    .t_mtj0 = 0.10,
                    .t_mtj1 = 0.45,
                    .peak_t = 0.30,
                    .n_stations = 26,
                    .n_radial = 10,
                    .color_tone = 0.50,
                    .epimysium = 0.16,
                    .bio = bio_forearm,
                });
            }

            // 5D. Extensor Indicis Proprius (EIP — deep distal ulna through Comp 4 -> ulnar side of Index MCP!)
            {
                const d0 = hr.digits[0];
                const eip_orig = ms.lerpV(us[2], us[3], 0.35).add(f.hand_dors.mul(0.003 * k));
                const eip_wp = [_]Vec3{
                    ms.lerpV(rs[3], us[3], 0.56).add(f.hand_dors.mul(0.0048 * k)),
                    hr.comp4_edc_eip.add(hr.h_rad.mul(0.0018 * hw)).add(hr.h_dors.mul(-0.0004 * hw)),
                    d0.mc_mid.add(d0.mc_dors.mul(d0.r_mc + 0.0010 * hw)).add(hr.h_uln.mul(0.0022 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "extensor_indicis",
                    .origin = eip_orig,
                    .insert = d0.mc_head.add(d0.mc_dors.mul(d0.r_mc * 1.40)).add(hr.h_uln.mul(0.0022 * hw)),
                    .waypoints = &eip_wp,
                    .outward_hint = f.hand_dors,
                    .origin_part = f.arm_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.wr_wrap_mask,
                    .part0 = f.arm_part,
                    .part1 = f.hand_part,
                    .bone_clearance_mm = 1.0,
                    .tendon_r0 = 0.0024,
                    .tendon_r1 = 0.0013,
                    .tendon_flat0 = 0.50,
                    .tendon_flat1 = 0.42,
                    .belly_w = 0.0050,
                    .belly_h_out = 0.0034,
                    .belly_h_in = 0.0026,
                    .t_mtj0 = 0.08,
                    .t_mtj1 = 0.36,
                    .peak_t = 0.26,
                    .n_stations = 20,
                    .n_radial = 8,
                    .color_tone = 0.46,
                    .epimysium = 0.14,
                    .bio = bio_forearm,
                });
            }

            // 5E. Dorsal Compartment 5: Extensor Digiti Minimi (EDM -> over ulnar head -> Pinky MCP!)
            {
                const d3 = hr.digits[3];
                const edm_wp = [_]Vec3{
                    ms.lerpV(rs[1], us[1], 0.68).add(f.hand_dors.mul(0.0114 * k)).add(f.hand_uln.mul(0.0064 * k)),
                    ms.lerpV(rs[3], us[3], 0.78).add(f.hand_dors.mul(0.0054 * k)).add(f.hand_uln.mul(0.0036 * k)),
                    hr.comp5_edm,
                    d3.mc_mid.add(d3.mc_dors.mul(d3.r_mc + 0.0012 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "extensor_digiti_minimi",
                    .origin = anc.hum_lat_epi[si].add(f.ua_post.mul(0.002 * k)),
                    .insert = d3.mc_head.add(d3.mc_dors.mul(d3.r_mc * 1.45)),
                    .waypoints = &edm_wp,
                    .outward_hint = ms.safeNorm(f.hand_dors.mul(0.84).add(f.hand_uln.mul(0.54)), f.hand_dors),
                    .origin_part = f.arm_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.wr_wrap_mask,
                    .part0 = f.arm_part,
                    .part1 = f.hand_part,
                    .bone_clearance_mm = 1.1,
                    .tendon_r0 = 0.0028,
                    .tendon_r1 = 0.0016,
                    .tendon_flat0 = 0.55,
                    .tendon_flat1 = 0.44,
                    .belly_w = 0.0070,
                    .belly_h_out = 0.0062,
                    .belly_h_in = 0.0044,
                    .t_mtj0 = 0.10,
                    .t_mtj1 = 0.46,
                    .peak_t = 0.30,
                    .n_stations = 26,
                    .n_radial = 10,
                    .color_tone = 0.46,
                    .epimysium = 0.16,
                    .bio = bio_forearm,
                });
            }

            // 5F. Dorsal Compartment 6: ECU (snug along `us[3]` & `us[4]` into dorsoulnar styloid groove — ZERO bowstringing!)
            {
                const ecu_wp = [_]Vec3{
                    us[1].add(f.hand_dors.mul(0.0118 * k)).add(f.hand_uln.mul(0.0046 * k)),
                    us[2].add(f.hand_dors.mul(0.0092 * k)).add(f.hand_uln.mul(0.0022 * k)),
                    us[3].add(f.hand_dors.mul(0.0038 * k)).add(f.hand_rad.mul(0.0028 * k)),
                    us[4].add(f.hand_dors.mul(0.0032 * k)).add(f.hand_rad.mul(0.0032 * k)),
                    hr.comp6_ecu,
                };
                try mb.addSculptedMuscle(.{
                    .name = "ecu",
                    .origin = anc.hum_lat_epi[si].add(f.ua_post.mul(0.004 * k)),
                    .insert = hr.digits[3].mc_base.add(hr.h_dors.mul(0.0024 * hw)).add(hr.h_uln.mul(0.0026 * hw)),
                    .waypoints = &ecu_wp,
                    .outward_hint = ms.safeNorm(f.hand_dors.mul(0.78).add(f.hand_uln.mul(0.62)), f.hand_dors),
                    .origin_part = f.arm_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.wr_wrap_mask,
                    .part0 = f.arm_part,
                    .part1 = f.hand_part,
                    .bone_clearance_mm = 1.1,
                    .tendon_r0 = 0.0048,
                    .tendon_r1 = 0.0018,
                    .tendon_flat0 = 0.56,
                    .tendon_flat1 = 0.50,
                    .belly_w = 0.0136,
                    .belly_h_out = 0.0116,
                    .belly_h_in = 0.0070,
                    .t_mtj0 = 0.08,
                    .t_mtj1 = 0.62,
                    .mtj_v_skew = 0.05,
                    .peak_t = 0.32,
                    .flatten_left = 0.26,
                    .flatten_right = 0.26,
                    .n_stations = 26,
                    .n_radial = 14,
                    .color_tone = 0.42,
                    .epimysium = 0.18,
                    .bio = bio_forearm,
                });
            }

            // -----------------------------------------------------------------
            // ANATOMICAL SNUFFBOX TRIO:
            //   Compartment 1 (Anterior-Radial Border): APL + EPB
            //   Compartment 3 (Posterior-Ulnar Border): EPL hooking crisply around Lister's Tubercle!
            // -----------------------------------------------------------------
            // 5G. Abductor Pollicis Longus (APL — oblique forearm outcropping -> Comp 1 -> radial base of MC1!)
            {
                const apl_orig = ms.lerpV(rs[1], us[1], 0.42).add(f.hand_dors.mul(0.005 * k));
                const apl_wp = [_]Vec3{
                    rs[2].add(f.hand_dors.mul(0.0082 * k)).add(f.hand_rad.mul(0.0036 * k)),
                    rs[3].add(f.hand_dors.mul(0.0062 * k)).add(f.hand_rad.mul(0.0066 * k)),
                    rs[4].add(f.hand_dors.mul(0.0028 * k)).add(f.hand_rad.mul(0.0068 * k)),
                    hr.comp1_apl_epb.add(hr.h_palm.mul(0.0014 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "abductor_pollicis_longus",
                    .origin = apl_orig,
                    .insert = hr.th_base.add(hr.h_rad.mul(0.0035 * hw)).add(hr.h_palm.mul(0.0012 * hw)),
                    .waypoints = &apl_wp,
                    .outward_hint = ms.safeNorm(f.hand_dors.mul(0.55).add(f.hand_rad.mul(0.84)), f.hand_rad),
                    .origin_part = f.arm_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.wr_wrap_mask,
                    .part0 = f.arm_part,
                    .part1 = f.hand_part,
                    .bone_clearance_mm = 1.0,
                    .tendon_r0 = 0.0032,
                    .tendon_r1 = 0.0017,
                    .tendon_flat0 = 0.50,
                    .tendon_flat1 = 0.48,
                    .belly_w = 0.0076,
                    .belly_h_out = 0.0052,
                    .belly_h_in = 0.0036,
                    .t_mtj0 = 0.12,
                    .t_mtj1 = 0.56,
                    .mtj_feather = 0.12,
                    .peak_t = 0.36,
                    .n_stations = 22,
                    .n_radial = 12,
                    .color_tone = 0.62,
                    .epimysium = 0.14,
                    .bio = bio_forearm,
                });
            }

            // 5H. Extensor Pollicis Brevis (EPB — Comp 1 -> taut anterior snuffbox border to thumb prox phalanx!)
            {
                const epb_orig = ms.lerpV(rs[2], rs[3], 0.25).add(f.hand_dors.mul(0.004 * k));
                const epb_wp = [_]Vec3{
                    rs[3].add(f.hand_dors.mul(0.0066 * k)).add(f.hand_rad.mul(0.0054 * k)),
                    hr.comp1_apl_epb.add(hr.h_dors.mul(0.0016 * hw)),
                    hr.th_base.add(hr.th_dors.mul(0.0056 * hw)).add(hr.th_rad.mul(0.0024 * hw)),
                    hr.th_mc_mid.add(hr.th_dors.mul(0.0054 * hw)).add(hr.th_rad.mul(0.0020 * hw)),
                    hr.th_mcp.add(hr.th_dors.mul(0.0058 * hw)).add(hr.th_rad.mul(0.0014 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "extensor_pollicis_brevis",
                    .origin = epb_orig,
                    .insert = hr.th_p_base.add(hr.th_p_dors.mul(0.0045 * hw)).add(hr.th_rad.mul(0.0010 * hw)),
                    .waypoints = &epb_wp,
                    .outward_hint = ms.safeNorm(hr.th_dors.mul(0.70).add(hr.h_rad.mul(0.70)), hr.th_dors),
                    .origin_part = f.arm_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.wr_wrap_mask,
                    .part0 = f.arm_part,
                    .part1 = f.hand_part,
                    .bone_clearance_mm = 1.0,
                    .tendon_r0 = 0.0026,
                    .tendon_r1 = 0.0016,
                    .tendon_flat0 = 0.50,
                    .tendon_flat1 = 0.46,
                    .belly_w = 0.0058,
                    .belly_h_out = 0.0040,
                    .belly_h_in = 0.0028,
                    .t_mtj0 = 0.09,
                    .t_mtj1 = 0.34,
                    .mtj_feather = 0.09,
                    .peak_t = 0.22,
                    .n_stations = 24,
                    .n_radial = 10,
                    .color_tone = 0.66,
                    .epimysium = 0.14,
                    .bio = bio_forearm,
                });
            }

            // 5I. Extensor Pollicis Longus (EPL — hooks around Lister's Tubercle Comp 3, taut posterior snuffbox cord -> thumb DIP!)
            {
                const epl_orig = ms.lerpV(us[1], us[2], 0.55).add(f.hand_dors.mul(0.004 * k));
                const epl_wp = [_]Vec3{
                    ms.lerpV(rs[2], us[2], 0.55).add(f.hand_dors.mul(0.0068 * k)),
                    hr.comp3_epl.add(hr.h_dors.mul(0.0012 * hw)), // exact Lister's tubercle pulley!
                    ms.lerpV(hr.comp3_epl, hr.th_mc_mid, 0.52).add(hr.h_dors.mul(0.0046 * hw)).add(hr.h_rad.mul(0.0010 * hw)),
                    hr.th_mcp.add(hr.th_dors.mul(0.0066 * hw)).add(hr.th_uln.mul(0.0016 * hw)),
                    hr.th_p_mid.add(hr.th_p_dors.mul(0.0050 * hw)),
                    hr.th_ip.add(hr.th_p_dors.mul(0.0044 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "extensor_pollicis_longus",
                    .origin = epl_orig,
                    .insert = hr.th_d_base.add(hr.th_d_dors.mul(0.0040 * hw)),
                    .waypoints = &epl_wp,
                    .outward_hint = ms.safeNorm(hr.h_dors.mul(0.84).add(hr.th_dors.mul(0.54)), hr.h_dors),
                    .origin_part = f.arm_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.wr_wrap_mask,
                    .part0 = f.arm_part,
                    .part1 = f.hand_part,
                    .bone_clearance_mm = 1.0,
                    .tendon_r0 = 0.0026,
                    .tendon_r1 = 0.0017,
                    .tendon_flat0 = 0.52,
                    .tendon_flat1 = 0.46,
                    .belly_w = 0.0056,
                    .belly_h_out = 0.0038,
                    .belly_h_in = 0.0028,
                    .t_mtj0 = 0.08,
                    .t_mtj1 = 0.27,
                    .mtj_feather = 0.08,
                    .peak_t = 0.17,
                    .n_stations = 28,
                    .n_radial = 10,
                    .color_tone = 0.56,
                    .epimysium = 0.14,
                    .bio = bio_forearm,
                });
            }
        }

        // 6. INTRINSIC HAND MUSCLES & 100% PURE-COLLAGEN DIGITAL TENDON CHAINS
        //    6A. Pure-Collagen Dorsal Extensor Expansions (Hoods) & Terminal Tendons (Digits 2..5 — ZERO red spots!)
        //    6B. 4 Dorsal Interossei (Sleek Bipennate FDI + 2nd/3rd/4th Interossei filling metacarpal spaces!)
        //    6C. Layered Thenar Eminence (APB + FPB + Adductor Pollicis) & Hypothenar Eminence (ADM + FDMB)
        //    6D. Pure-Collagen Palmar Flexor Tendons (FPL + 4 Finger Flexor Tendons hugging all 5 digits!)
        {
            const d_ext_prox_names = [4][]const u8{
                "extensor_hood_index",
                "extensor_hood_middle",
                "extensor_hood_ring",
                "extensor_hood_pinky",
            };
            const d_ext_dist_names = [4][]const u8{
                "extensor_terminal_index",
                "extensor_terminal_middle",
                "extensor_terminal_ring",
                "extensor_terminal_pinky",
            };
            for (0..4) |di| {
                const dg = hr.digits[di];
                const is_pk = (di == 3);
                const w_mc: f32 = (if (is_pk) @as(f32, 0.0014) else @as(f32, 0.0017)) * hw;
                const w_hood: f32 = (if (is_pk) @as(f32, 0.0024) else @as(f32, 0.0030)) * hw; // iconic diamond dorsal expansion over MCP!
                const w_pip: f32 = (if (is_pk) @as(f32, 0.0015) else @as(f32, 0.0018)) * hw;
                const w_dip: f32 = (if (is_pk) @as(f32, 0.0011) else @as(f32, 0.0013)) * hw;

                // Segment 1: Distal metacarpal -> broadened diamond MCP dorsal hood -> PIP central slip
                const p_mc = ms.lerpV(dg.mc_mid, dg.mc_head, 0.45).add(dg.mc_dors.mul(dg.r_mc + 0.0012 * hw));
                const p_hood = ms.lerpV(dg.mc_head, dg.p_base, 0.42).add(dg.p_dors.mul(dg.r_mc * 1.48 + 0.0012 * hw));
                const p_pip = dg.pip.add(dg.p_dors.mul(dg.r_p * 1.25 + 0.0008 * hw));
                try addTendonRibbon(
                    mb,
                    d_ext_prox_names[di],
                    p_mc,
                    p_hood,
                    p_pip,
                    hr.h_rad,
                    ms.safeNorm(dg.mc_dors.mul(0.45).add(dg.p_dors.mul(0.55)), dg.p_dors),
                    w_mc,
                    w_hood,
                    w_pip,
                    0.0013,
                    f.hand_mask,
                    f.hand_part,
                    null,
                    false,
                    false,
                    0.85,
                    null,
                    0.0,
                );

                // Segment 2: Proximal phalanx mid -> middle phalanx dorsal -> distal phalanx dorsal base
                const p_p2 = dg.p_mid.add(dg.p_dors.mul(dg.r_p * 1.10 + 0.0008 * hw));
                const p_m2 = dg.m_mid.add(dg.m_dors.mul(dg.r_p * 0.96 + 0.0007 * hw));
                const p_d2 = dg.d_base.add(dg.d_dors.mul(dg.r_p * 0.85));
                try addTendonRibbon(
                    mb,
                    d_ext_dist_names[di],
                    p_p2,
                    p_m2,
                    p_d2,
                    hr.h_rad,
                    ms.safeNorm(dg.m_dors.mul(0.65).add(dg.d_dors.mul(0.35)), dg.m_dors),
                    w_pip * 1.05,
                    w_dip * 1.15,
                    w_dip,
                    0.0011,
                    f.hand_mask,
                    f.hand_part,
                    null,
                    false,
                    true,
                    0.75,
                    null,
                    0.0,
                );
            }

            // Thumb Dorsal Extensor Expansion (continuous crisp white hood across thumb MCP -> IP -> distal base!)
            {
                const th_h0 = hr.th_mcp.add(hr.th_dors.mul(0.0058 * hw));
                const th_hm = hr.th_p_mid.add(hr.th_p_dors.mul(0.0046 * hw));
                const th_h1 = hr.th_d_base.add(hr.th_d_dors.mul(0.0036 * hw));
                try addTendonRibbon(
                    mb,
                    "extensor_hood_thumb",
                    th_h0,
                    th_hm,
                    th_h1,
                    hr.th_rad,
                    ms.safeNorm(hr.th_p_dors.mul(0.65).add(hr.th_d_dors.mul(0.35)), hr.th_p_dors),
                    0.0024 * hw,
                    0.0020 * hw,
                    0.0015 * hw,
                    0.0013,
                    f.hand_mask,
                    f.hand_part,
                    null,
                    false,
                    true,
                    0.75,
                    null,
                    0.0,
                );
            }

            // 6B. Dorsal Interossei 1..4 (Ref 2 & Ref 3!)
            // 1st Dorsal Interosseous (FDI — sculpted bipennate web wedge seated cleanly in MC1–MC2 plane!)
            {
                const d0 = hr.digits[0];
                const fdi_ins = d0.p_base.add(hr.h_rad.mul(d0.r_p * 1.20)).add(hr.h_dors.mul(0.0008 * hw));
                // MC1-side head (sleek radial belly filling 1st web without ballooning palmarly!)
                const fdi_rad_orig = ms.lerpV(hr.th_base, hr.th_mc_mid, 0.38).add(hr.th_uln.mul(0.0036 * hw));
                const fdi_rad_wp = [_]Vec3{
                    ms.lerpV(hr.th_mc_mid, d0.mc_mid, 0.48).add(hr.h_dors.mul(0.0020 * hw)),
                    ms.lerpV(hr.th_mcp, d0.mc_head, 0.62).add(hr.h_dors.mul(0.0018 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "first_dorsal_interosseous_rad",
                    .origin = fdi_rad_orig,
                    .insert = fdi_ins,
                    .waypoints = &fdi_rad_wp,
                    .outward_hint = ms.safeNorm(hr.h_dors.mul(0.88).add(hr.h_rad.mul(0.46)), hr.h_dors),
                    .origin_part = f.hand_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.hand_mask,
                    .part0 = f.hand_part,
                    .bone_clearance_mm = 0.85,
                    .tendon_r0 = 0.0028,
                    .tendon_r1 = 0.0018,
                    .tendon_flat0 = 0.56,
                    .tendon_flat1 = 0.52,
                    .belly_w = 0.0072,
                    .belly_h_out = 0.0044,
                    .belly_h_in = 0.0034,
                    .t_mtj0 = 0.06,
                    .t_mtj1 = 0.86,
                    .peak_t = 0.46,
                    .pennation = .bipennate,
                    .n_stations = 16,
                    .n_radial = 14,
                    .color_tone = 0.46,
                    .epimysium = 0.12,
                    .bio = bio_hand,
                });

                // MC2-side head (fills ulnar half of 1st web space tightly against MC2 shaft!)
                const fdi_uln_orig = d0.mc_base.add(hr.h_rad.mul(0.0032 * hw)).add(hr.h_dors.mul(0.0010 * hw));
                const fdi_uln_wp = [_]Vec3{
                    d0.mc_mid.add(hr.h_rad.mul(0.0048 * hw)).add(hr.h_dors.mul(0.0024 * hw)),
                    ms.lerpV(d0.mc_mid, d0.mc_head, 0.72).add(hr.h_rad.mul(0.0052 * hw)).add(hr.h_dors.mul(0.0020 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "first_dorsal_interosseous_uln",
                    .origin = fdi_uln_orig,
                    .insert = fdi_ins,
                    .waypoints = &fdi_uln_wp,
                    .outward_hint = ms.safeNorm(hr.h_dors.mul(0.90).add(hr.h_rad.mul(0.42)), hr.h_dors),
                    .origin_part = f.hand_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.hand_mask,
                    .part0 = f.hand_part,
                    .bone_clearance_mm = 0.85,
                    .tendon_r0 = 0.0026,
                    .tendon_r1 = 0.0016,
                    .tendon_flat0 = 0.56,
                    .tendon_flat1 = 0.52,
                    .belly_w = 0.0062,
                    .belly_h_out = 0.0044,
                    .belly_h_in = 0.0034,
                    .t_mtj0 = 0.06,
                    .t_mtj1 = 0.86,
                    .peak_t = 0.50,
                    .pennation = .unipennate,
                    .n_stations = 16,
                    .n_radial = 12,
                    .color_tone = 0.42,
                    .epimysium = 0.12,
                    .bio = bio_hand,
                });
            }

            // 2nd, 3rd & 4th Dorsal Interossei (fill the 3 intermetacarpal spaces cleanly on dorsal & palmar hand!)
            const dio_names = [3][]const u8{
                "dorsal_interosseous_2",
                "dorsal_interosseous_3",
                "dorsal_interosseous_4",
            };
            for (0..3) |ii| {
                const da = hr.digits[ii];
                const db = hr.digits[ii + 1];
                const cleft_base = ms.lerpV(da.mc_base, db.mc_base, 0.50);
                const cleft_mid = ms.lerpV(da.mc_mid, db.mc_mid, 0.50);
                const cleft_head = ms.lerpV(da.mc_head, db.mc_head, 0.50);
                const ins_pt = switch (ii) {
                    0 => hr.digits[1].p_base.add(hr.h_rad.mul(hr.digits[1].r_p * 1.15)),
                    1 => hr.digits[1].p_base.add(hr.h_uln.mul(hr.digits[1].r_p * 1.15)),
                    else => hr.digits[2].p_base.add(hr.h_uln.mul(hr.digits[2].r_p * 1.15)),
                };
                const dio_wp = [_]Vec3{
                    ms.lerpV(cleft_base, cleft_mid, 0.65).add(hr.h_dors.mul(0.0010 * hw)),
                    ms.lerpV(cleft_mid, cleft_head, 0.55).add(hr.h_dors.mul(0.0008 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = dio_names[ii],
                    .origin = cleft_base,
                    .insert = ins_pt,
                    .waypoints = &dio_wp,
                    .outward_hint = hr.h_dors,
                    .origin_part = f.hand_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.hand_mask,
                    .part0 = f.hand_part,
                    .wrap_bone = false,
                    .bone_clearance_mm = 0.6,
                    .tendon_r0 = 0.0022,
                    .tendon_r1 = 0.0015,
                    .tendon_flat0 = 0.60,
                    .tendon_flat1 = 0.55,
                    .belly_w = if (ii == 2) 0.0044 else 0.0048,
                    .belly_h_out = 0.0042,
                    .belly_h_in = 0.0042,
                    .t_mtj0 = 0.08,
                    .t_mtj1 = 0.84,
                    .peak_t = 0.46,
                    .pennation = .bipennate,
                    .n_stations = 14,
                    .n_radial = 10,
                    .color_tone = 0.38,
                    .epimysium = 0.10,
                    .bio = bio_hand,
                });
            }

            // 6C. LAYERED THENAR EMINENCE (APB + FPB + Adductor Pollicis) & HYPOTHENAR (ADM + FDMB) — Ref 4!
            {
                // Abductor Pollicis Brevis (superficial outer radial pad of the thenar heel!)
                const apb_orig = ms.lerpV(hr.scaphoid_tub, hr.trapezium_ridge, 0.42).add(hr.h_palm.mul(0.0015 * hw));
                const apb_ins = hr.th_p_base.add(hr.th_rad.mul(0.0038 * hw)).add(hr.th_palm.mul(0.0022 * hw));
                const apb_wp = [_]Vec3{
                    hr.th_base.add(hr.h_palm.mul(0.0068 * hw)).add(hr.h_rad.mul(0.0028 * hw)),
                    hr.th_mc_mid.add(hr.h_palm.mul(0.0072 * hw)).add(hr.h_rad.mul(0.0030 * hw)),
                    ms.lerpV(hr.th_mc_mid, hr.th_mcp, 0.70).add(hr.h_palm.mul(0.0048 * hw)).add(hr.h_rad.mul(0.0022 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "abductor_pollicis_brevis",
                    .origin = apb_orig,
                    .insert = apb_ins,
                    .waypoints = &apb_wp,
                    .outward_hint = ms.safeNorm(hr.h_palm.mul(0.76).add(hr.h_rad.mul(0.65)), hr.h_palm),
                    .origin_part = f.hand_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.hand_mask,
                    .part0 = f.hand_part,
                    .bone_clearance_mm = 1.0,
                    .tendon_r0 = 0.0044,
                    .tendon_r1 = 0.0024,
                    .tendon_flat0 = 0.55,
                    .tendon_flat1 = 0.56,
                    .belly_w = 0.0106,
                    .belly_h_out = 0.0072,
                    .belly_h_in = 0.0050,
                    .t_mtj0 = 0.06,
                    .t_mtj1 = 0.88,
                    .peak_t = 0.42,
                    .n_stations = 18,
                    .n_radial = 14,
                    .color_tone = 0.60,
                    .epimysium = 0.12,
                    .bio = bio_hand,
                });

                // Flexor Pollicis Brevis (plump palmar-ulnar pad of the thenar eminence flanking central palm crease!)
                const fpb_orig = ms.lerpV(hr.carpal_tunnel_c, hr.trapezium_ridge, 0.55).add(hr.h_palm.mul(0.0020 * hw));
                const fpb_ins = hr.th_mcp.add(hr.th_palm.mul(0.0044 * hw)).add(hr.th_uln.mul(0.0014 * hw));
                const fpb_wp = [_]Vec3{
                    ms.lerpV(hr.carpal_tunnel_c, hr.th_mc_mid, 0.48).add(hr.h_palm.mul(0.0080 * hw)),
                    ms.lerpV(hr.th_mc_mid, hr.digits[0].mc_mid, 0.28).add(hr.h_palm.mul(0.0068 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "flexor_pollicis_brevis",
                    .origin = fpb_orig,
                    .insert = fpb_ins,
                    .waypoints = &fpb_wp,
                    .outward_hint = ms.safeNorm(hr.h_palm.mul(0.92).add(hr.h_rad.mul(0.36)), hr.h_palm),
                    .origin_part = f.hand_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.hand_mask,
                    .part0 = f.hand_part,
                    .bone_clearance_mm = 1.0,
                    .tendon_r0 = 0.0042,
                    .tendon_r1 = 0.0024,
                    .tendon_flat0 = 0.54,
                    .tendon_flat1 = 0.56,
                    .belly_w = 0.0100,
                    .belly_h_out = 0.0070,
                    .belly_h_in = 0.0048,
                    .t_mtj0 = 0.06,
                    .t_mtj1 = 0.88,
                    .peak_t = 0.44,
                    .n_stations = 18,
                    .n_radial = 14,
                    .color_tone = 0.54,
                    .epimysium = 0.12,
                    .bio = bio_hand,
                });

                // Adductor Pollicis (broad triangular fan from MC3 palmar crest to thumb MCP ulnar sesamoid — fills palmar web!)
                const add_orig = [_]Vec3{
                    hr.digits[1].mc_base.add(hr.h_palm.mul(0.0036 * hw)),
                    hr.digits[1].mc_mid.add(hr.h_palm.mul(0.0038 * hw)),
                    ms.lerpV(hr.digits[1].mc_mid, hr.digits[1].mc_head, 0.72).add(hr.h_palm.mul(0.0036 * hw)),
                };
                const add_ins = [_]Vec3{
                    hr.th_mcp.add(hr.th_uln.mul(0.0036 * hw)).add(hr.th_palm.mul(0.0024 * hw)),
                    hr.th_p_base.add(hr.th_uln.mul(0.0034 * hw)).add(hr.th_palm.mul(0.0018 * hw)),
                };
                try mb.addMuscleSheet(.{
                    .name = "adductor_pollicis",
                    .origin_curve = &add_orig,
                    .insert_curve = &add_ins,
                    .mid_bias = hr.h_palm.mul(0.0032 * hw),
                    .outward_hint = hr.h_palm,
                    .origin_part = f.hand_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.hand_mask,
                    .part0 = f.hand_part,
                    .bone_clearance_mm = 0.9,
                    .thickness_out = 0.0048,
                    .thickness_in = 0.0034,
                    .edge_thick = 0.0012,
                    .t_mtj0 = 0.06,
                    .t_mtj1 = 0.88,
                    .mtj_feather = 0.08,
                    .peak_v = 0.46,
                    .fascicle_grooves = 2,
                    .nu = 8,
                    .nv = 10,
                    .color_tone = 0.44,
                    .epimysium = 0.10,
                    .bio = bio_hand,
                });

                // Hypothenar: Abductor Digiti Minimi (ADM — lush outer ulnar border pad of the palm!)
                const d3 = hr.digits[3];
                const adm_wp = [_]Vec3{
                    d3.mc_base.add(hr.h_palm.mul(0.0050 * hw)).add(hr.h_uln.mul(0.0044 * hw)),
                    d3.mc_mid.add(hr.h_palm.mul(0.0056 * hw)).add(hr.h_uln.mul(0.0050 * hw)),
                    ms.lerpV(d3.mc_mid, d3.mc_head, 0.72).add(hr.h_palm.mul(0.0040 * hw)).add(hr.h_uln.mul(0.0036 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "abductor_digiti_minimi",
                    .origin = anc.pisiform[si],
                    .insert = d3.p_base.add(hr.h_uln.mul(d3.r_p * 1.25)),
                    .waypoints = &adm_wp,
                    .outward_hint = ms.safeNorm(hr.h_palm.mul(0.68).add(hr.h_uln.mul(0.73)), hr.h_uln),
                    .origin_part = f.hand_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.hand_mask,
                    .part0 = f.hand_part,
                    .bone_clearance_mm = 1.0,
                    .tendon_r0 = 0.0038,
                    .tendon_r1 = 0.0020,
                    .tendon_flat0 = 0.58,
                    .tendon_flat1 = 0.54,
                    .belly_w = 0.0076,
                    .belly_h_out = 0.0062,
                    .belly_h_in = 0.0042,
                    .t_mtj0 = 0.06,
                    .t_mtj1 = 0.88,
                    .peak_t = 0.44,
                    .n_stations = 18,
                    .n_radial = 14,
                    .color_tone = 0.50,
                    .epimysium = 0.12,
                    .bio = bio_hand,
                });

                // Hypothenar: Flexor Digiti Minimi Brevis (FDMB — palmar cushion along MC5 shaft!)
                const fdmb_wp = [_]Vec3{
                    ms.lerpV(hr.hook_of_hamate, d3.mc_mid, 0.52).add(hr.h_palm.mul(0.0064 * hw)).add(hr.h_uln.mul(0.0012 * hw)),
                    ms.lerpV(d3.mc_mid, d3.mc_head, 0.62).add(hr.h_palm.mul(0.0054 * hw)).add(hr.h_uln.mul(0.0010 * hw)),
                };
                try mb.addSculptedMuscle(.{
                    .name = "flexor_digiti_minimi_brevis",
                    .origin = hr.hook_of_hamate.add(hr.h_palm.mul(0.0012 * hw)),
                    .insert = d3.p_base.add(hr.h_palm.mul(d3.r_p * 1.20)).add(hr.h_uln.mul(0.0016 * hw)),
                    .waypoints = &fdmb_wp,
                    .outward_hint = ms.safeNorm(hr.h_palm.mul(0.90).add(hr.h_uln.mul(0.42)), hr.h_palm),
                    .origin_part = f.hand_mask,
                    .insert_part = f.hand_mask,
                    .wrap_part = f.hand_mask,
                    .part0 = f.hand_part,
                    .bone_clearance_mm = 1.0,
                    .tendon_r0 = 0.0034,
                    .tendon_r1 = 0.0018,
                    .tendon_flat0 = 0.56,
                    .tendon_flat1 = 0.54,
                    .belly_w = 0.0066,
                    .belly_h_out = 0.0056,
                    .belly_h_in = 0.0038,
                    .t_mtj0 = 0.06,
                    .t_mtj1 = 0.88,
                    .peak_t = 0.44,
                    .n_stations = 16,
                    .n_radial = 12,
                    .color_tone = 0.46,
                    .epimysium = 0.12,
                    .bio = bio_hand,
                });
            }

            // 6D. 100% PURE-COLLAGEN PALMAR DIGITAL FLEXOR TENDONS & SHEATHS (FPL + 4 Finger Flexors — ZERO red spots!)
            {
                // Flexor Pollicis Longus (FPL: carpal tunnel -> thumb MCP -> thumb distal phalanx palmar base!)
                const fpl_p0 = hr.carpal_tunnel_c.add(hr.h_rad.mul(0.0046 * hw)).add(hr.h_palm.mul(0.0014 * hw));
                const fpl_pm = hr.th_mc_mid.add(hr.th_palm.mul(0.0054 * hw));
                const fpl_p1 = hr.th_mcp.add(hr.th_palm.mul(0.0056 * hw));
                try addTendonRibbon(
                    mb,
                    "fpl_tendon_prox",
                    fpl_p0,
                    fpl_pm,
                    fpl_p1,
                    hr.th_rad,
                    hr.th_palm,
                    0.0018 * hw,
                    0.0018 * hw,
                    0.0017 * hw,
                    0.0018,
                    f.hand_mask,
                    f.hand_part,
                    null,
                    false,
                    false,
                    0.90,
                    null,
                    0.0,
                );
                const fpl_d0 = hr.th_mcp.add(hr.th_palm.mul(0.0052 * hw));
                const fpl_dm = hr.th_p_mid.add(hr.th_p_dors.mul(-0.0048 * hw));
                const fpl_d1 = hr.th_d_base.add(hr.th_d_dors.mul(-0.0038 * hw));
                try addTendonRibbon(
                    mb,
                    "fpl_tendon_dist",
                    fpl_d0,
                    fpl_dm,
                    fpl_d1,
                    hr.th_rad,
                    hr.th_p_dors.mul(-1.0),
                    0.0017 * hw,
                    0.0016 * hw,
                    0.0014 * hw,
                    0.0017,
                    f.hand_mask,
                    f.hand_part,
                    null,
                    false,
                    true,
                    0.85,
                    null,
                    0.0,
                );

                // 4 Palmar Finger Flexor Tendon + Sheath Bundles (Digits 2..5: 2 seamless collagen ribbons each!)
                const d_flex_prox_names = [4][]const u8{
                    "flexor_tendon_palm_index",
                    "flexor_tendon_palm_middle",
                    "flexor_tendon_palm_ring",
                    "flexor_tendon_palm_pinky",
                };
                const d_flex_dist_names = [4][]const u8{
                    "flexor_tendon_digit_index",
                    "flexor_tendon_digit_middle",
                    "flexor_tendon_digit_ring",
                    "flexor_tendon_digit_pinky",
                };
                const ct_lat_off = [4]f32{ 0.0044, 0.0014, -0.0016, -0.0044 };
                for (0..4) |di| {
                    const dg = hr.digits[di];
                    const is_pk = (di == 3);
                    const fw_p: f32 = (if (is_pk) @as(f32, 0.0016) else @as(f32, 0.0020)) * hw;
                    const fw_d: f32 = (if (is_pk) @as(f32, 0.0014) else @as(f32, 0.0017)) * hw;

                    // Segment 1: Carpal tunnel -> palmar metacarpal arch -> proximal phalanx palmar sheath
                    const fp0 = hr.carpal_tunnel_c.add(hr.h_rad.mul(ct_lat_off[di] * hw)).add(hr.h_palm.mul(0.0014 * hw));
                    const fpm = dg.mc_head.add(dg.mc_dors.mul(-(dg.r_mc * 1.50 + 0.0024 * hw)));
                    const fp1 = dg.pip.add(dg.p_dors.mul(-(dg.r_p * 1.28 + 0.0012 * hw)));
                    try addTendonRibbon(
                        mb,
                        d_flex_prox_names[di],
                        fp0,
                        fpm,
                        fp1,
                        hr.h_rad,
                        ms.safeNorm(hr.h_palm.mul(0.60).add(dg.p_dors.mul(-0.40)), hr.h_palm),
                        fw_p * 0.90,
                        fw_p * 1.12,
                        fw_d * 1.05,
                        0.0020,
                        f.hand_mask,
                        f.hand_part,
                        null,
                        false,
                        false,
                        0.90,
                        null,
                        0.0,
                    );

                    // Segment 2: Proximal phalanx mid -> middle phalanx palmar sheath -> distal phalanx palmar base
                    const fd0 = dg.p_mid.add(dg.p_dors.mul(-(dg.r_p * 1.18 + 0.0012 * hw)));
                    const fdm = dg.m_mid.add(dg.m_dors.mul(-(dg.r_p * 1.00 + 0.0010 * hw)));
                    const fd1 = dg.d_base.add(dg.d_dors.mul(-dg.r_p * 0.90));
                    try addTendonRibbon(
                        mb,
                        d_flex_dist_names[di],
                        fd0,
                        fdm,
                        fd1,
                        hr.h_rad,
                        ms.safeNorm(dg.m_dors.mul(-0.65).add(dg.d_dors.mul(-0.35)), hr.h_palm),
                        fw_d * 1.05,
                        fw_d * 0.95,
                        fw_d * 0.80,
                        0.0017,
                        f.hand_mask,
                        f.hand_part,
                        null,
                        false,
                        true,
                        0.80,
                        null,
                        0.0,
                    );
                }
            }
        }
    }

    // Snapshot all arm & hand muscles/tendons into fast BVH (~1.5ms) so Triceps Horseshoe, Bicipital Aponeurosis,
    // Extensor/Flexor Retinacula & Palmar Aponeurosis drape 100% FLUSH over all underlying tendons!
    var arm_mid = try mb.captureLayerSurface();
    defer arm_mid.deinit();

    // =========================================================================
    // PASS 3 (COPLANAR SUPERFICIAL APONEUROSES, JUNCTURAE & WRIST RETINACULA — DRAPED OVER `arm_mid`!)
    // =========================================================================
    for (frames) |f| {
        const si = f.si;
        const h2 = anc.hum_shaft[si][2];
        const h3 = anc.hum_shaft[si][3];
        const h4 = anc.hum_shaft[si][4];
        const hr = f.hand;
        const hw = hr.hw;
        const hsl = hr.hsl;
        const st_ua_tri = ms.evalBioState(sp, bio_upper_arm, f.vol_triceps);

        // 7A. Iconic Flat Pearlescent Triceps Horseshoe Aponeurosis (`ref_03` & `ref_05`!)
        {
            const hs_half_w = (0.0160 + 0.0028 * st_ua_tri.width_scale) * k;
            const hs_apex_c = ms.lerpV(h2, h3, 0.08).add(f.ua_post.mul(0.015 * k));
            const hs_sh_c = ms.lerpV(h2, h3, 0.52).add(f.ua_post.mul(0.013 * k));
            const hs_orig = [_]Vec3{
                hs_sh_c.add(f.ua_lat.mul(hs_half_w * 0.94)).add(f.ua_down.mul(0.006 * k)),
                hs_apex_c.add(f.ua_lat.mul(hs_half_w * 0.54)).add(f.ua_down.mul(0.005 * k)),
                hs_apex_c.add(f.ua_post.mul(0.0015 * k)),
                hs_apex_c.add(f.ua_med.mul(hs_half_w * 0.54)).add(f.ua_down.mul(0.005 * k)),
                hs_sh_c.add(f.ua_med.mul(hs_half_w * 0.94)).add(f.ua_down.mul(0.006 * k)),
            };
            const hs_mid_c = ms.lerpV(h3, h4, 0.60).add(f.ua_post.mul(0.014 * k));
            const hs_mid = [_]Vec3{
                hs_mid_c.add(f.ua_lat.mul(hs_half_w * 0.82)),
                hs_mid_c.add(f.ua_lat.mul(hs_half_w * 0.42)).add(f.ua_post.mul(0.0012 * k)),
                hs_mid_c.add(f.ua_post.mul(0.0016 * k)),
                hs_mid_c.add(f.ua_med.mul(hs_half_w * 0.42)).add(f.ua_post.mul(0.0012 * k)),
                hs_mid_c.add(f.ua_med.mul(hs_half_w * 0.82)),
            };
            const olec = anc.olecranon[si];
            const hs_ins = [_]Vec3{
                olec.add(f.ua_lat.mul(0.0112 * k)),
                olec.add(f.ua_lat.mul(0.0056 * k)),
                olec,
                olec.add(f.ua_med.mul(0.0056 * k)),
                olec.add(f.ua_med.mul(0.0112 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "triceps_horseshoe_aponeurosis",
                .origin_curve = &hs_orig,
                .insert_curve = &hs_ins,
                .mid_curve = &hs_mid,
                .outward_hint = f.ua_post,
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .snap_origin = false,
                .snap_insert = true,
                .wrap_bone = true,
                .insert_outward_mm = 0.22,
                .bone_clearance_mm = 2.0,
                .thickness = 0.0022,
                .nu = 14,
                .nv = 18,
                .drape_surface = &arm_mid,
                .drape_clearance_mm = 0.72,
                .pin_drape_v0 = false,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = true,
            });
        }

        // 7B. Bicipital Aponeurosis (Lacertus Fibrosus) — smooth, clean, zero-floating oblique fascia ribbon!
        {
            const bi_dist_med = ms.lerpV(f.elbow_mid, anc.radial_tub[si], 0.16).add(f.ua_ant.mul(0.0115 * k)).add(f.ua_med.mul(0.0032 * k));
            const ap_orig = [_]Vec3{
                bi_dist_med.add(f.ua_up.mul(0.006 * k)),
                bi_dist_med,
                bi_dist_med.add(f.ua_down.mul(0.006 * k)).add(f.ua_med.mul(0.0012 * k)),
            };
            const fa_p0 = ms.lerpV(anc.hum_med_epi[si], anc.ulna_shaft[si][1], 0.25);
            const fa_p1 = ms.lerpV(anc.hum_med_epi[si], anc.ulna_shaft[si][1], 0.44);
            const fa_p2 = ms.lerpV(anc.hum_med_epi[si], anc.ulna_shaft[si][1], 0.62);
            const ap_ins = [_]Vec3{
                fa_p0.add(f.ua_ant.mul(0.0105 * k)).add(f.ua_med.mul(0.0035 * k)),
                fa_p1.add(f.ua_ant.mul(0.0100 * k)).add(f.ua_med.mul(0.0040 * k)),
                fa_p2.add(f.ua_ant.mul(0.0090 * k)).add(f.ua_med.mul(0.0040 * k)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "bicipital_aponeurosis",
                .origin_curve = &ap_orig,
                .insert_curve = &ap_ins,
                .mid_bias = f.ua_ant.mul(0.0020 * k).add(f.ua_med.mul(0.0014 * k)),
                .outward_hint = ms.safeNorm(f.ua_ant.mul(0.78).add(f.ua_med.mul(0.62)), f.ua_ant),
                .origin_part = f.arm_mask,
                .insert_part = f.arm_mask,
                .wrap_part = f.arm_mask,
                .part0 = f.arm_part,
                .snap_origin = false,
                .snap_insert = false,
                .wrap_bone = true,
                .bone_clearance_mm = 1.6,
                .thickness = 0.0014,
                .nu = 10,
                .nv = 14,
                .drape_surface = &arm_mid,
                .drape_clearance_mm = 0.72,
                .pin_drape_v0 = false,
                .pin_drape_v1 = false,
                .drape_shrinkwrap = true,
            });
        }

        // 7C. CRISP OBLIQUE WRIST EXTENSOR RETINACULUM — TAUT SMOOTH COLLAGEN BAND OUTSIDE ALL 6 COMPARTMENTS!
        //     `drape_shrinkwrap = false` keeps band taut across intertendon valleys (zero surface dimples/creases!)
        //     while still pushing smoothly outside EVERY underlying extensor tendon — Ref 2 & Ref 3!
        {
            const er_rad_edge = [_]Vec3{
                hr.rad_lat_rim_prox.add(hr.h_palm.mul(0.0026 * hw)),
                ms.lerpV(hr.rad_lat_rim_prox, hr.rad_lat_rim_dist, 0.50).add(hr.h_palm.mul(0.0030 * hw)),
                hr.rad_lat_rim_dist.add(hr.h_palm.mul(0.0024 * hw)),
            };
            const er_uln_edge = [_]Vec3{
                hr.ulna_sty_dors.add(hr.h_dist.mul(-0.006 * hsl)).add(hr.h_uln.mul(0.0020 * hw)),
                ms.lerpV(hr.ulna_sty_dors, hr.triquetrum_dors, 0.52).add(hr.h_uln.mul(0.0024 * hw)),
                ms.lerpV(hr.triquetrum_dors, anc.pisiform[si], 0.55).add(hr.h_dist.mul(0.0035 * hsl)),
            };
            const er_mid_prox = ms.lerpV(hr.lister_tub, hr.ulna_head_dors, 0.44).add(hr.h_dors.mul(0.0034 * hw)).add(hr.h_dist.mul(-0.004 * hsl));
            const er_mid_cent = ms.lerpV(hr.comp3_epl, hr.comp4_edc_eip, 0.55).add(hr.h_dors.mul(0.0036 * hw));
            const er_mid_dist = hr.carpal_dors_arch.add(hr.h_dors.mul(0.0036 * hw)).add(hr.h_dist.mul(0.002 * hsl));
            const er_mid = [_]Vec3{ er_mid_prox, er_mid_cent, er_mid_dist };

            try mb.addAponeurosisSheet(.{
                .name = "extensor_retinaculum",
                .origin_curve = &er_rad_edge,
                .insert_curve = &er_uln_edge,
                .mid_curve = &er_mid,
                .outward_hint = hr.h_dors,
                .origin_part = f.arm_mask,
                .insert_part = f.wr_wrap_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.hand_part,
                .part1 = f.arm_part,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.20,
                .insert_outward_mm = 0.20,
                .wrap_bone = true,
                .bone_clearance_mm = 2.4,
                .thickness = 0.0027,
                .nu = 8,
                .nv = 24,
                .drape_surface = &arm_mid,
                .drape_clearance_mm = 1.05,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = false, // taut smooth bridge over all 6 extensor compartments!
            });
        }

        // 7D. WRIST FLEXOR RETINACULUM (Transverse Carpal Ligament) — TAUT BRIDGE OVER CARPAL TUNNEL!
        {
            const fr_rad_edge = [_]Vec3{
                hr.scaphoid_tub,
                ms.lerpV(hr.scaphoid_tub, hr.trapezium_ridge, 0.50),
                hr.trapezium_ridge,
            };
            const fr_uln_edge = [_]Vec3{
                anc.pisiform[si],
                ms.lerpV(anc.pisiform[si], hr.hook_of_hamate, 0.50),
                hr.hook_of_hamate,
            };
            const fr_mid = [_]Vec3{
                hr.carpal_tunnel_c.add(hr.h_dist.mul(-0.006 * hsl)).add(hr.h_palm.mul(0.0038 * hw)),
                hr.carpal_tunnel_c.add(hr.h_palm.mul(0.0040 * hw)),
                hr.carpal_tunnel_c.add(hr.h_dist.mul(0.006 * hsl)).add(hr.h_palm.mul(0.0038 * hw)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "flexor_retinaculum",
                .origin_curve = &fr_rad_edge,
                .insert_curve = &fr_uln_edge,
                .mid_curve = &fr_mid,
                .outward_hint = hr.h_palm,
                .origin_part = f.hand_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.wr_wrap_mask,
                .part0 = f.hand_part,
                .part1 = f.arm_part,
                .snap_origin = true,
                .snap_insert = true,
                .origin_outward_mm = 0.18,
                .insert_outward_mm = 0.18,
                .wrap_bone = true,
                .bone_clearance_mm = 2.2,
                .thickness = 0.0025,
                .nu = 8,
                .nv = 20,
                .drape_surface = &arm_mid,
                .drape_clearance_mm = 0.95,
                .pin_drape_v0 = true,
                .pin_drape_v1 = true,
                .drape_shrinkwrap = false,
            });
        }

        // 7E. TRIANGULAR PALMAR APONEUROSIS — TAUT FAN COVERING CENTRAL PALM FLEXOR TENDONS!
        {
            const pa_orig = [_]Vec3{
                hr.carpal_tunnel_c.add(hr.h_dist.mul(0.004 * hsl)).add(hr.h_palm.mul(0.0042 * hw)).add(hr.h_rad.mul(0.0086 * hw)),
                hr.carpal_tunnel_c.add(hr.h_dist.mul(0.004 * hsl)).add(hr.h_palm.mul(0.0046 * hw)),
                hr.carpal_tunnel_c.add(hr.h_dist.mul(0.004 * hsl)).add(hr.h_palm.mul(0.0042 * hw)).add(hr.h_uln.mul(0.0086 * hw)),
            };
            const pa_ins = [_]Vec3{
                ms.lerpV(hr.digits[0].mc_mid, hr.digits[0].mc_head, 0.84).add(hr.h_palm.mul(0.0054 * hw)),
                ms.lerpV(hr.digits[1].mc_mid, hr.digits[1].mc_head, 0.86).add(hr.h_palm.mul(0.0056 * hw)),
                ms.lerpV(hr.digits[2].mc_mid, hr.digits[2].mc_head, 0.86).add(hr.h_palm.mul(0.0054 * hw)),
                ms.lerpV(hr.digits[3].mc_mid, hr.digits[3].mc_head, 0.84).add(hr.h_palm.mul(0.0050 * hw)),
            };
            try mb.addAponeurosisSheet(.{
                .name = "palmar_aponeurosis",
                .origin_curve = &pa_orig,
                .insert_curve = &pa_ins,
                .mid_bias = hr.h_palm.mul(0.0022 * hw),
                .outward_hint = hr.h_palm,
                .origin_part = f.hand_mask,
                .insert_part = f.hand_mask,
                .wrap_part = f.hand_mask,
                .part0 = f.hand_part,
                .snap_origin = false,
                .snap_insert = false,
                .wrap_bone = true,
                .bone_clearance_mm = 1.8,
                .thickness = 0.0018,
                .nu = 12,
                .nv = 12,
                .drape_surface = &arm_mid,
                .drape_clearance_mm = 0.72,
                .pin_drape_v0 = false,
                .pin_drape_v1 = false,
                .drape_shrinkwrap = false,
            });
        }

        // 7F. PURE-COLLAGEN DORSAL JUNCTURAE TENDINUM (Oblique intertendinous bridges across MC2-3, MC3-4, MC4-5 — Ref 3!)
        {
            const j_names = [3][]const u8{
                "junctura_tendinum_2_3",
                "junctura_tendinum_3_4",
                "junctura_tendinum_4_5",
            };
            const t_src = [3]f32{ 0.56, 0.58, 0.62 };
            const t_dst = [3]f32{ 0.74, 0.78, 0.76 };
            for (0..3) |ji| {
                const da = hr.digits[ji];
                const db = hr.digits[ji + 1];
                const pa = ms.lerpV(da.mc_mid, da.mc_head, t_src[ji]).add(da.mc_dors.mul(da.r_mc * 1.15 + 0.0016 * hw));
                const pb = ms.lerpV(db.mc_mid, db.mc_head, t_dst[ji]).add(db.mc_dors.mul(db.r_mc * 1.15 + 0.0016 * hw));
                const mid_j = ms.lerpV(pa, pb, 0.50).add(hr.h_dors.mul(0.0012 * hw));
                const span_dir = ms.safeNorm(pb.sub(pa), hr.h_uln);
                const lat_j = ms.safeNorm(span_dir.cross(hr.h_dors), hr.h_dist);
                try addTendonRibbon(
                    mb,
                    j_names[ji],
                    pa,
                    mid_j,
                    pb,
                    lat_j,
                    hr.h_dors,
                    0.0013 * hw,
                    0.0014 * hw,
                    0.0013 * hw,
                    0.0011,
                    f.hand_mask,
                    f.hand_part,
                    null,
                    false,
                    false,
                    0.85,
                    &arm_mid,
                    0.35,
                );
            }
        }
    }
}
