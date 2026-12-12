const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ba = @import("../anchors.zig");
const ms = @import("sculpt.zig");

const Vec3 = math.Vec3;
const Bone = spec.Bone;
const v3 = ms.v3;
const mixDir = ms.mixDir;
const mixDir3 = ms.mixDir3;
const off1 = ms.off1;
const off2 = ms.off2;
const off3 = ms.off3;
const lerpV = ms.lerpV;
const safeNorm = ms.safeNorm;
const wp = ms.wp;
const crv = ms.crv;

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
    h_dist: Vec3,
    h_dors: Vec3,
    h_palm: Vec3,
    h_rad: Vec3,
    h_uln: Vec3,
    hsl: f32,
    hw: f32,
    br: f32,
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
    comp1_apl_epb: Vec3,
    comp2_ecrl_ecrb: Vec3,
    comp3_epl: Vec3,
    comp4_edc_eip: Vec3,
    comp5_edm: Vec3,
    comp6_ecu: Vec3,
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
    digits: [4]DigitChain,
};

fn handDirW(at: *const ms.LandmarkAtlas, bone: Bone, orig: Vec3, d: Vec3) Vec3 {
    return safeNorm(at.pt(bone, orig.add(d.mul(0.01))).sub(at.pt(bone, orig)), d);
}

fn rotPalmar(fwd: Vec3, dors: Vec3, ang: f32) Vec3 {
    return safeNorm(fwd.mul(@cos(ang)).add(dors.mul(-@sin(ang))), fwd);
}

fn buildHandRig(atlas: *const ms.LandmarkAtlas, anc: *const ba.OsteoAnchors, side: f32, si: usize) HandRig {
    const sp = atlas.sp;
    const k = sp.height / 1.629;
    const br = k * (1.0 + 0.12 * sp.sex) * (1.0 - 0.10 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
    const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
    const b_hd: Bone = if (side > 0) .hand_l else .hand_r;

    const sh = atlas.bind_joints[@backingInt(b_ua)];
    const el = atlas.bind_joints[@backingInt(b_fa)];
    const wr = atlas.bind_joints[@backingInt(b_hd)];

    const p_hum_prox = sh.add(v3(-side * (0.002 + 0.005 * sp.stylize_anime) * k, (-0.012 + 0.008 * sp.stylize_anime) * k, -0.002 * k));
    const h_vec = el.sub(p_hum_prox);
    const hy = h_vec.mul(1.0 / @max(ms.vecLen(h_vec), 0.12));
    const hz = safeNorm(v3(0, 0, 1).sub(hy.mul(hy.z)), v3(0, 0, 1));
    const hx = safeNorm(hz.cross(hy).mul(side), v3(side, 0, 0));

    const f_vec = wr.sub(el);
    const fy = f_vec.mul(1.0 / @max(ms.vecLen(f_vec), 0.12));
    const fz = safeNorm(v3(0, 0, 1).sub(fy.mul(fy.z)), v3(0, 0, 1));
    const fx = safeNorm(fz.cross(fy).mul(side), v3(side, 0, 0));

    const rad_prox_b = off3(el, hx, 0.0115 * br, hy, 0.0116 * k, hz, 0.0056 * br);
    const rad_dist_b = off3(wr, fx, 0.0004 * br, fy, -0.0018 * k, fz, 0.0068 * br);
    const r_vec = rad_dist_b.sub(rad_prox_b);
    const r_len = @max(ms.vecLen(r_vec), 0.12);
    const r_uy = r_vec.mul(1.0 / r_len);
    const r_uz = safeNorm(v3(0, 0, 1).sub(r_uy.mul(r_uy.z)), v3(0, 0, 1));
    const r_ux = safeNorm(r_uz.cross(r_uy).mul(side), v3(side, 0, 0));
    const r_fr = ms.LimbFrame.fromAxes(rad_prox_b, r_ux, r_uy, r_uz);

    const ulna_prox_b = off3(el, hx, -0.0062 * br, hy, 0.0025 * k, hz, 0.0038 * br);
    const ulna_dist_b = off3(wr, fx, 0.0012 * br, fy, -0.0048 * k, fz, -0.0114 * br);
    const u_vec = ulna_dist_b.sub(ulna_prox_b);
    const u_len = @max(ms.vecLen(u_vec), 0.12);
    const u_uy = u_vec.mul(1.0 / u_len);
    const u_uz = safeNorm(hz.sub(u_uy.mul(hz.dot(u_uy))), v3(0, 0, 1));
    const u_ux = safeNorm(u_uz.cross(u_uy).mul(side), v3(side, 0, 0));
    const u_fr = ms.LimbFrame.fromAxes(ulna_prox_b, u_ux, u_uy, u_uz);

    const h_dist_b = safeNorm(fy.add(v3(side * 0.14, -0.05, 0.08)), fy);
    const h_dors_b = safeNorm(v3(0, 0, 1).cross(h_dist_b).mul(side), v3(side, 0, 0));
    const h_rad_b = safeNorm(h_dist_b.cross(h_dors_b).mul(side), v3(0, 0, 1));
    const h_fr = ms.LimbFrame.fromAxes(wr, h_rad_b, h_dors_b, h_dist_b);

    const hsl = (sp.hand_len * (0.82 - 0.20 * sp.stylize_anime)) / 0.177;
    const hw = hsl * (0.82 - 0.18 * sp.stylize_anime + 0.08 * sp.sex);
    const hrob = 1.0 + 0.12 * (1.0 - sp.stylize_anime);
    const curl_k = 1.0 - 0.84 * sp.stylize_anime;

    const h_dors_w = handDirW(atlas, b_hd, wr, h_dors_b);
    const h_rad_w = handDirW(atlas, b_hd, wr, h_rad_b);

    const th_base_b = h_fr.map(0.0190 * hw, (-0.0044 + 0.0035 * sp.stylize_anime) * hw, (0.0228 + 0.012 * sp.stylize_anime) * hsl);
    const th_mc_dir_b = safeNorm(h_rad_b.mul(0.50).add(h_dors_b.mul(-0.34 * curl_k)).add(h_dist_b.mul(0.796)), h_dist_b);
    const th_dors_raw_b = h_dors_b.mul(0.72).add(h_rad_b.mul(0.69));
    const th_dors_b = safeNorm(th_dors_raw_b.sub(th_mc_dir_b.mul(th_dors_raw_b.dot(th_mc_dir_b))), h_dors_b);
    const th_palm_b = th_dors_b.mul(-1.0);
    const th_rad_b = safeNorm(th_mc_dir_b.cross(th_dors_b).mul(side), h_rad_b);

    const th_mcp_b = th_base_b.add(th_mc_dir_b.mul(0.042 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
    const th_p_dir_b = safeNorm(th_mc_dir_b.mul(0.95).add(th_palm_b.mul(0.20 * curl_k)).add(h_rad_b.mul(-0.14)), th_mc_dir_b);
    const th_p_j0_b = th_mcp_b.add(th_p_dir_b.mul(0.0038 * hsl));
    const th_ip_b = th_p_j0_b.add(th_p_dir_b.mul(0.0275 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
    const th_p_dors_b = safeNorm(th_dors_b.sub(th_p_dir_b.mul(th_dors_b.dot(th_p_dir_b))), th_dors_b);

    const th_d_dir_b = safeNorm(th_p_dir_b.mul(0.95).add(th_palm_b.mul(0.28 * curl_k)), th_p_dir_b);
    const th_d_j0_b = th_ip_b.add(th_d_dir_b.mul(0.0032 * hsl));
    const th_d_end_b = th_d_j0_b.add(th_d_dir_b.mul(0.0195 * hsl * (1.0 - 0.18 * sp.stylize_anime)));
    const th_d_dors_b = safeNorm(th_dors_b.sub(th_d_dir_b.mul(th_dors_b.dot(th_d_dir_b))), th_p_dors_b);

    const th_dors_w = handDirW(atlas, b_hd, th_base_b, th_dors_b);
    const th_rad_w = handDirW(atlas, b_hd, th_base_b, th_rad_b);

    const FSpec = struct { mc_base: [3]f32, mc_head: [3]f32, r_mc: f32, len_p: f32, len_m: f32, len_d: f32, r_p: f32, splay: f32, flex_mcp: f32, flex_pip: f32, flex_dip: f32 };
    const fspecs = [4]FSpec{
        .{ .mc_base = .{ 0.0092, 0.0006, 0.0258 }, .mc_head = .{ 0.0182, 0.0004, 0.0865 }, .r_mc = 0.0036, .len_p = 0.0365, .len_m = 0.0220, .len_d = 0.0155, .r_p = 0.0033, .splay = 0.07, .flex_mcp = 0.16, .flex_pip = 0.24, .flex_dip = 0.14 },
        .{ .mc_base = .{ -0.0002, 0.0020, 0.0262 }, .mc_head = .{ 0.0042, 0.0024, 0.0888 }, .r_mc = 0.0037, .len_p = 0.0410, .len_m = 0.0255, .len_d = 0.0165, .r_p = 0.0034, .splay = 0.01, .flex_mcp = 0.21, .flex_pip = 0.28, .flex_dip = 0.17 },
        .{ .mc_base = .{ -0.0082, 0.0008, 0.0260 }, .mc_head = .{ -0.0090, 0.0004, 0.0820 }, .r_mc = 0.0034, .len_p = 0.0375, .len_m = 0.0235, .len_d = 0.0160, .r_p = 0.0031, .splay = -0.05, .flex_mcp = 0.26, .flex_pip = 0.33, .flex_dip = 0.20 },
        .{ .mc_base = .{ -0.0150, -0.0014, 0.0252 }, .mc_head = .{ -0.0208, -0.0026, 0.0758 }, .r_mc = 0.0032, .len_p = 0.0295, .len_m = 0.0176, .len_d = 0.0148, .r_p = 0.0028, .splay = -0.11, .flex_mcp = 0.31, .flex_pip = 0.38, .flex_dip = 0.23 },
    };

    var digits: [4]DigitChain = undefined;
    for (fspecs, 0..) |fs, fi| {
        const mc0_b = h_fr.map(fs.mc_base[0] * hw, fs.mc_base[1] * hw, fs.mc_base[2] * hsl);
        const mc1_b = h_fr.map(fs.mc_head[0] * hw, fs.mc_head[1] * hw, fs.mc_head[2] * hsl);
        const mc_dir_b = safeNorm(mc1_b.sub(mc0_b), h_dist_b);
        const mc_dors_b = safeNorm(h_dors_b.sub(mc_dir_b.mul(h_dors_b.dot(mc_dir_b))), h_dors_b);
        const f_base_dir_b = safeNorm(h_dist_b.add(h_rad_b.mul(fs.splay)), h_dist_b);
        const f_dors0_b = safeNorm(h_dors_b.sub(f_base_dir_b.mul(h_dors_b.dot(f_base_dir_b))), h_dors_b);

        const a1 = fs.flex_mcp * curl_k;
        const p_dir_b = rotPalmar(f_base_dir_b, f_dors0_b, a1);
        const p_dors_b = safeNorm(f_dors0_b.sub(p_dir_b.mul(f_dors0_b.dot(p_dir_b))), f_dors0_b);
        const j_pip_b = mc1_b.add(p_dir_b.mul((fs.len_p + 0.0044) * hsl));

        const a2 = a1 + fs.flex_pip * curl_k;
        const m_dir_b = rotPalmar(f_base_dir_b, f_dors0_b, a2);
        const m_dors_b = safeNorm(f_dors0_b.sub(m_dir_b.mul(f_dors0_b.dot(m_dir_b))), f_dors0_b);
        const j_dip_b = j_pip_b.add(m_dir_b.mul((fs.len_m + 0.0034) * hsl));

        const d_dir_b = rotPalmar(f_base_dir_b, f_dors0_b, a2 + fs.flex_dip * curl_k);
        const d_dors_b = safeNorm(f_dors0_b.sub(d_dir_b.mul(f_dors0_b.dot(d_dir_b))), f_dors0_b);

        digits[fi] = .{
            .mc_base = atlas.pt(b_hd, mc0_b.add(mc_dir_b.mul(0.0055 * hw))),
            .mc_mid = atlas.pt(b_hd, lerpV(mc0_b, mc1_b, 0.50).add(mc_dors_b.mul(0.0020 * hsl))),
            .mc_head = atlas.pt(b_hd, mc1_b),
            .p_base = atlas.pt(b_hd, mc1_b.add(p_dir_b.mul(0.0060 * hsl))),
            .p_mid = atlas.pt(b_hd, lerpV(mc1_b, j_pip_b, 0.50)),
            .pip = atlas.pt(b_hd, j_pip_b),
            .m_base = atlas.pt(b_hd, j_pip_b.add(m_dir_b.mul(0.0045 * hsl))),
            .m_mid = atlas.pt(b_hd, lerpV(j_pip_b, j_dip_b, 0.50)),
            .dip = atlas.pt(b_hd, j_dip_b),
            .d_base = atlas.pt(b_hd, j_dip_b.add(d_dir_b.mul(0.0045 * hsl))),
            .mc_dors = handDirW(atlas, b_hd, mc0_b, mc_dors_b),
            .p_dors = handDirW(atlas, b_hd, mc1_b, p_dors_b),
            .m_dors = handDirW(atlas, b_hd, j_pip_b, m_dors_b),
            .d_dors = handDirW(atlas, b_hd, j_dip_b, d_dors_b),
            .r_mc = fs.r_mc * hw * hrob,
            .r_p = fs.r_p * hw * hrob,
        };
    }

    return .{
        .h_dist = handDirW(atlas, b_hd, wr, h_dist_b),
        .h_dors = h_dors_w,
        .h_palm = h_dors_w.mul(-1.0),
        .h_rad = h_rad_w,
        .h_uln = h_rad_w.mul(-1.0),
        .hsl = hsl,
        .hw = hw,
        .br = br,
        .lister_tub = r_fr.mapAtlas(atlas, b_fa, v3(0.0102 * br, r_len - 0.0080 * k, 0.0024 * br)),
        .rad_lat_rim_prox = r_fr.mapAtlas(atlas, b_fa, v3(-0.0010 * br, r_len - 0.0155 * k, 0.0138 * br)),
        .rad_lat_rim_dist = r_fr.mapAtlas(atlas, b_fa, v3(0.0010 * br, r_len + 0.0040 * k, 0.0152 * br)),
        .ulna_head_dors = u_fr.mapAtlas(atlas, b_fa, v3(0.0068 * br, u_len - 0.0032 * k, 0.0005 * br)),
        .ulna_sty_dors = anc.ulnar_styloid[si],
        .triquetrum_dors = h_fr.mapAtlas(atlas, b_hd, v3(-0.0128 * hw, 0.0038 * hw, 0.0096 * hsl)),
        .scaphoid_tub = h_fr.mapAtlas(atlas, b_hd, v3(0.0152 * hw, -0.0048 * hw, 0.0112 * hsl)),
        .trapezium_ridge = h_fr.mapAtlas(atlas, b_hd, v3(0.0182 * hw, -0.0066 * hw, 0.0205 * hsl)),
        .hook_of_hamate = h_fr.mapAtlas(atlas, b_hd, v3(-0.0088 * hw, -0.0072 * hw, 0.0212 * hsl)),
        .carpal_tunnel_c = h_fr.mapAtlas(atlas, b_hd, v3(0.0025 * hw, -0.0062 * hw, 0.0155 * hsl)),
        .carpal_dors_arch = h_fr.mapAtlas(atlas, b_hd, v3(0.0015 * hw, 0.0078 * hw, 0.0095 * hsl)),
        .comp1_apl_epb = r_fr.mapAtlas(atlas, b_fa, v3(0.0030 * br, r_len - 0.0020 * k, 0.0162 * br)),
        .comp2_ecrl_ecrb = r_fr.mapAtlas(atlas, b_fa, v3(0.0096 * br, r_len - 0.0040 * k, 0.0086 * br)),
        .comp3_epl = r_fr.mapAtlas(atlas, b_fa, v3(0.0102 * br, r_len - 0.0040 * k, -0.0005 * br)),
        .comp4_edc_eip = r_fr.mapAtlas(atlas, b_fa, v3(0.0098 * br, r_len - 0.0015 * k, -0.0062 * br)),
        .comp5_edm = u_fr.mapAtlas(atlas, b_fa, v3(0.0078 * br, u_len + 0.0015 * k, 0.0042 * br)),
        .comp6_ecu = u_fr.mapAtlas(atlas, b_fa, v3(0.0068 * br, u_len + 0.0020 * k, -0.0048 * br)),
        .th_base = atlas.pt(b_hd, th_base_b.add(th_mc_dir_b.mul(0.005 * hw))),
        .th_mc_mid = atlas.pt(b_hd, lerpV(th_base_b, th_mcp_b, 0.50)),
        .th_mcp = atlas.pt(b_hd, th_mcp_b),
        .th_p_base = atlas.pt(b_hd, th_mcp_b.add(th_p_dir_b.mul(0.0065 * hw))),
        .th_p_mid = atlas.pt(b_hd, lerpV(th_p_j0_b, th_ip_b, 0.50)),
        .th_ip = atlas.pt(b_hd, th_ip_b),
        .th_d_base = atlas.pt(b_hd, th_ip_b.add(th_d_dir_b.mul(0.0052 * hw))),
        .th_d_mid = atlas.pt(b_hd, lerpV(th_d_j0_b, th_d_end_b, 0.45)),
        .th_dors = th_dors_w,
        .th_palm = th_dors_w.mul(-1.0),
        .th_p_dors = handDirW(atlas, b_hd, th_mcp_b, th_p_dors_b),
        .th_d_dors = handDirW(atlas, b_hd, th_ip_b, th_d_dors_b),
        .th_rad = th_rad_w,
        .th_uln = th_rad_w.mul(-1.0),
        .digits = digits,
    };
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

    const bio_deltoid: ms.MuscleBioProfile = .{ .pcsa_gain = 1.25, .tendon_mass_gain = 0.05, .sex_gain = 0.18, .concave_factor = 0.22, .anime_soften = 0.16 };
    const bio_upper_arm: ms.MuscleBioProfile = .{ .pcsa_gain = 1.25, .tendon_mass_gain = 0.04, .sex_gain = 0.18, .concave_factor = 0.16, .anime_soften = 0.14 };
    const bio_triceps_long: ms.MuscleBioProfile = .{ .pcsa_gain = 1.25, .tendon_mass_gain = 0.04, .sex_gain = 0.18, .concave_factor = 0.18, .ptosis_gain = 0.65, .anime_soften = 0.14 };
    const bio_forearm: ms.MuscleBioProfile = .{ .pcsa_gain = 0.88, .tendon_mass_gain = 0.04, .sex_gain = 0.15, .concave_factor = 0.12, .anime_soften = 0.18 };
    const bio_hand: ms.MuscleBioProfile = .{ .pcsa_gain = 0.45, .tendon_mass_gain = 0.04, .sex_gain = 0.10, .concave_factor = 0.08, .anime_soften = 0.26 };

    var frames: [2]ArmFrame = undefined;
    for ([2]f32{ 1.0, -1.0 }, 0..) |side, fi| {
        const si = ba.sideIdx(side);
        const arm_mask = ba.armMask(side);
        const hand_mask = ba.handMask(side);
        const b_ua: Bone = if (side > 0) .upper_arm_l else .upper_arm_r;
        const b_fa: Bone = if (side > 0) .forearm_l else .forearm_r;
        const b_hd: Bone = if (side > 0) .hand_l else .hand_r;

        const elbow_mid = lerpV(anc.hum_med_epi[si], anc.hum_lat_epi[si], 0.5);
        const wrist_mid = lerpV(anc.radial_styloid[si], anc.ulnar_styloid[si], 0.5);
        const ua_down = safeNorm(elbow_mid.sub(anc.hum_head[si]), v3(0, -1, 0));
        const lat_raw = anc.hum_lat_epi[si].sub(anc.hum_med_epi[si]);
        const ua_lat = safeNorm(lat_raw.sub(ua_down.mul(lat_raw.dot(ua_down))), v3(side, 0, 0));
        const ua_ant = safeNorm(ua_down.cross(ua_lat).mul(side), v3(0, 0, 1));
        const ua_med = ua_lat.mul(-1.0);
        const ua_post = ua_ant.mul(-1.0);

        const fa_down = safeNorm(wrist_mid.sub(elbow_mid), ua_down);
        const dors_raw = anc.carpal_dorsal[si].sub(anc.carpal_volar[si]);
        const hand_dors = safeNorm(dors_raw.sub(fa_down.mul(dors_raw.dot(fa_down))), v3(side, 0, 0));
        const hand_palm = hand_dors.mul(-1.0);
        const rad_raw = anc.radial_styloid[si].sub(anc.ulnar_styloid[si]);
        const hand_rad = safeNorm(rad_raw.sub(fa_down.mul(rad_raw.dot(fa_down))), v3(0, 0, 1));

        const sh_bind = atlas.bind_joints[@backingInt(b_ua)];
        const el_bind = atlas.bind_joints[@backingInt(b_fa)];
        const wr_bind = atlas.bind_joints[@backingInt(b_hd)];
        const rad_tub_bind = lerpV(el_bind, wr_bind, 0.14);
        const sh_posed_ref = atlas.pt(b_ua, sh_bind);
        const olec_bind = el_bind.add(v3(0, -0.012 * k, -0.016 * k));

        frames[fi] = .{
            .side = side,
            .si = si,
            .arm_part = ba.armPart(side),
            .hand_part = ba.handPart(side),
            .arm_mask = arm_mask,
            .hand_mask = hand_mask,
            .sh_wrap_mask = torso_mask | arm_mask,
            .wr_wrap_mask = arm_mask | hand_mask,
            .elbow_mid = elbow_mid,
            .wrist_mid = wrist_mid,
            .ua_down = ua_down,
            .ua_up = ua_down.mul(-1.0),
            .ua_lat = ua_lat,
            .ua_med = ua_med,
            .ua_ant = ua_ant,
            .ua_post = ua_post,
            .fa_down = fa_down,
            .hand_dors = hand_dors,
            .hand_palm = hand_palm,
            .hand_rad = hand_rad,
            .hand_uln = hand_rad.mul(-1.0),
            .fa_mid_flex = safeNorm(ua_ant.mul(0.50).add(ua_med.mul(0.50)).add(hand_palm.mul(0.45)), hand_palm),
            .fa_mid_ext = safeNorm(ua_post.mul(0.45).add(ua_lat.mul(0.55)).add(hand_dors.mul(0.50)), hand_dors),
            .fa_mid_rad = safeNorm(ua_lat.mul(0.55).add(ua_ant.mul(0.45)).add(hand_rad.mul(0.50)), hand_rad),
            .vol_biceps = ms.computeVolRatio(sh_bind, rad_tub_bind, sh_posed_ref, atlas.pt(b_fa, rad_tub_bind)),
            .vol_triceps = ms.computeVolRatio(sh_bind, olec_bind, sh_posed_ref, atlas.pt(b_fa, olec_bind)),
            .hand = buildHandRig(atlas, anc, side, si),
        };
    }

    for (frames) |f| {
        const si = f.si;
        const h1 = anc.hum_shaft[si][1];
        const h2 = anc.hum_shaft[si][2];
        const h3 = anc.hum_shaft[si][3];
        const h4 = anc.hum_shaft[si][4];
        const rs = anc.radius_shaft[si];
        const us = anc.ulna_shaft[si];
        const hr = f.hand;
        const s_arm = mb.scope(.{ .origin_part = f.arm_mask, .insert_part = f.arm_mask, .wrap_part = f.arm_mask, .part0 = f.arm_part }).withBio(bio_upper_arm);

        const deep_items = [_]ms.SculptedSpec{
            .{ .name = "brachialis", .origin = off2(lerpV(h1, h2, 0.34), f.ua_ant, 0.005 * k, f.ua_med, 0.002 * k), .insert = anc.ulna_coronoid[si], .waypoints = wp(.{ off2(h2, f.ua_ant, 0.0125 * k, f.ua_med, 0.0025 * k), off2(h3, f.ua_ant, 0.0145 * k, f.ua_med, 0.0035 * k), off2(h4, f.ua_ant, 0.0140 * k, f.ua_med, 0.0025 * k) }), .outward_hint = mixDir(f.ua_ant, 0.92, f.ua_med, 0.38), .bone_clearance_mm = 1.5, .tendon_r0 = 0.0086, .tendon_r1 = 0.0060, .tendon_flat0 = 0.46, .tendon_flat1 = 0.48, .belly_w = 0.0285, .belly_h_out = 0.0135, .belly_h_in = 0.0082, .t_mtj0 = 0.05, .t_mtj1 = 0.89, .mtj_feather = 0.07, .mtj_v_skew = 0.03, .peak_t = 0.56, .n_stations = 22, .n_radial = 16, .color_tone = 0.30, .epimysium = 0.14, .vol_ratio = f.vol_biceps },
            .{ .name = "brachialis_lateral", .origin = off2(anc.deltoid_tub[si], f.ua_up, 0.012 * k, f.ua_lat, 0.002 * k), .insert = off1(anc.ulna_coronoid[si], f.ua_lat, 0.004 * k), .waypoints = wp(.{ off2(h2, f.ua_lat, 0.0138 * k, f.ua_ant, 0.0032 * k), off2(h3, f.ua_lat, 0.0148 * k, f.ua_ant, 0.0052 * k), off2(h4, f.ua_lat, 0.0105 * k, f.ua_ant, 0.0105 * k) }), .outward_hint = mixDir(f.ua_lat, 0.86, f.ua_ant, 0.50), .bone_clearance_mm = 1.5, .tendon_r0 = 0.0070, .tendon_r1 = 0.0048, .tendon_flat0 = 0.52, .tendon_flat1 = 0.50, .belly_w = 0.0172, .belly_h_out = 0.0122, .belly_h_in = 0.0076, .t_mtj0 = 0.03, .t_mtj1 = 0.87, .mtj_feather = 0.06, .peak_t = 0.48, .flatten_left = 0.16, .flatten_right = 0.16, .n_stations = 20, .n_radial = 14, .color_tone = 0.36, .epimysium = 0.14, .vol_ratio = f.vol_biceps },
            .{ .name = "coracobrachialis", .origin = anc.coracoid[si], .insert = off1(lerpV(h2, h3, 0.25), f.ua_med, 0.008 * k), .waypoints = wp(.{ off2(lerpV(anc.coracoid[si], h1, 0.50), f.ua_med, 0.013 * k, f.ua_ant, 0.002 * k), off2(lerpV(h1, h2, 0.52), f.ua_med, 0.0155 * k, f.ua_ant, 0.001 * k) }), .outward_hint = mixDir(f.ua_med, 0.84, f.ua_ant, 0.54), .origin_part = torso_mask, .wrap_part = f.sh_wrap_mask, .bone_clearance_mm = 1.6, .tendon_r0 = 0.0044, .tendon_r1 = 0.0046, .tendon_flat0 = 0.65, .tendon_flat1 = 0.55, .belly_w = 0.0138, .belly_h_out = 0.0114, .belly_h_in = 0.0078, .t_mtj0 = 0.10, .t_mtj1 = 0.86, .peak_t = 0.48, .n_stations = 18, .n_radial = 12, .color_tone = 0.28, .epimysium = 0.14 },
            .{ .name = "triceps_medial", .origin = off2(lerpV(h1, h2, 0.44), f.ua_post, 0.007 * k, f.ua_med, 0.002 * k), .insert = anc.olecranon[si], .waypoints = wp(.{ off2(h2, f.ua_post, 0.0112 * k, f.ua_med, 0.0030 * k), off2(h3, f.ua_post, 0.0116 * k, f.ua_med, 0.0045 * k), off2(h4, f.ua_post, 0.0108 * k, f.ua_med, 0.0038 * k) }), .outward_hint = mixDir(f.ua_post, 0.92, f.ua_med, 0.38), .bone_clearance_mm = 1.5, .tendon_r0 = 0.0086, .tendon_r1 = 0.0080, .tendon_flat0 = 0.45, .tendon_flat1 = 0.40, .belly_w = 0.0315, .belly_h_out = 0.0108, .belly_h_in = 0.0076, .t_mtj0 = 0.05, .t_mtj1 = 0.91, .mtj_feather = 0.08, .peak_t = 0.64, .n_stations = 20, .n_radial = 14, .color_tone = 0.30, .epimysium = 0.16, .vol_ratio = f.vol_triceps },
            .{ .name = "fds", .origin = off1(anc.hum_med_epi[si], f.ua_down, 0.004 * k), .insert = lerpV(anc.carpal_volar[si], hr.digits[1].mc_mid, 0.32), .waypoints = wp(.{ off1(lerpV(us[1], rs[1], 0.46), f.hand_palm, 0.0112 * k), off1(lerpV(us[2], rs[2], 0.46), f.hand_palm, 0.0088 * k), off1(lerpV(us[3], rs[3], 0.48), f.hand_palm, 0.0052 * k), off1(hr.carpal_tunnel_c, hr.h_palm, 0.0010 * k) }), .outward_hint = f.hand_palm, .insert_part = f.hand_mask, .wrap_part = f.wr_wrap_mask, .part1 = f.hand_part, .bone_clearance_mm = 1.3, .tendon_r0 = 0.0054, .tendon_r1 = 0.0028, .tendon_flat0 = 0.55, .tendon_flat1 = 0.42, .belly_w = 0.0176, .belly_h_out = 0.0110, .belly_h_in = 0.0074, .t_mtj0 = 0.09, .t_mtj1 = 0.68, .peak_t = 0.36, .n_stations = 22, .n_radial = 14, .color_tone = 0.28, .epimysium = 0.14, .bio = bio_forearm },
        };
        try s_arm.addSculptedList(&deep_items);
    }

    var arm_deep = try mb.captureLayerSurface();
    defer arm_deep.deinit();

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

        const s_arm = mb.scope(.{ .origin_part = f.arm_mask, .insert_part = f.arm_mask, .wrap_part = f.arm_mask, .part0 = f.arm_part }).withBio(bio_upper_arm);
        const s_sh_arm = mb.scope(.{ .origin_part = torso_mask, .insert_part = f.arm_mask, .wrap_part = f.sh_wrap_mask, .part0 = .torso, .part1 = f.arm_part }).withBio(bio_deltoid);
        const s_fa = mb.scope(.{ .origin_part = f.arm_mask, .insert_part = f.hand_mask, .wrap_part = f.wr_wrap_mask, .part0 = f.arm_part, .part1 = f.hand_part }).withBio(bio_forearm);
        const s_hand = mb.scope(.{ .origin_part = f.hand_mask, .insert_part = f.hand_mask, .wrap_part = f.hand_mask, .part0 = f.hand_part }).withBio(bio_hand);
        const s_hand_rib = s_hand.withOutward(0.20, 0.20);

        {
            const dt = anc.deltoid_tub[si];
            const gt = anc.hum_greater_tub[si];
            const acro = anc.acromion[si];
            const clav_ac = anc.clavicle_curve[si][6];
            const dt_ant_hi = off2(dt, f.ua_ant, 0.0082 * k, f.ua_up, 0.007 * k);
            const dt_ant = off2(dt, f.ua_ant, 0.0042 * k, f.ua_up, 0.0015 * k);
            const dt_tip = off2(dt, f.ua_down, 0.012 * k, f.ua_lat, 0.0018 * k);
            const dt_post = off2(dt, f.ua_post, 0.0046 * k, f.ua_up, 0.0015 * k);
            const dt_post_hi = off2(dt, f.ua_post, 0.0085 * k, f.ua_up, 0.007 * k);

            const d_ant_orig = [5]Vec3{ off1(lerpV(anc.clavicle_curve[si][3], anc.clavicle_curve[si][4], 0.42), f.ua_ant, 0.002 * k), off1(anc.clavicle_curve[si][4], f.ua_ant, 0.003 * k), off1(anc.clavicle_curve[si][5], f.ua_ant, 0.003 * k), off1(clav_ac, f.ua_ant, 0.003 * k), off2(acro, f.ua_lat, 0.003 * k, f.ua_ant, 0.002 * k) };
            const d_post_orig = [5]Vec3{ off1(lerpV(acro, anc.scapula_spine[si][3], 0.55), f.ua_post, 0.002 * k), off1(anc.scapula_spine[si][3], f.ua_down, 0.002 * k), off1(anc.scapula_spine[si][2], f.ua_down, 0.003 * k), off1(anc.scapula_spine[si][1], f.ua_down, 0.004 * k), off1(lerpV(anc.scapula_spine[si][0], anc.scapula_spine[si][1], 0.35), f.ua_down, 0.004 * k) };

            try s_sh_arm.addSheetList(&.{
                .{ .name = "deltoid_anterior", .origin_curve = crv(&d_ant_orig), .insert_curve = crv(.{ dt_ant_hi, dt_ant, dt_tip }), .mid_curve = crv(.{ off2(lerpV(d_ant_orig[0], dt_ant_hi, 0.48), f.ua_ant, 0.020 * k, f.ua_lat, 0.007 * k), off2(lerpV(d_ant_orig[1], dt_ant_hi, 0.48), f.ua_ant, 0.021 * k, f.ua_lat, 0.013 * k), off2(lerpV(d_ant_orig[2], dt_ant, 0.48), f.ua_ant, 0.019 * k, f.ua_lat, 0.018 * k), off2(lerpV(d_ant_orig[3], dt_ant, 0.48), f.ua_ant, 0.015 * k, f.ua_lat, 0.021 * k), off2(lerpV(d_ant_orig[4], dt_tip, 0.48), f.ua_ant, 0.009 * k, f.ua_lat, 0.022 * k) }), .outward_hint = mixDir3(f.ua_ant, 0.72, f.ua_lat, 0.66, f.ua_up, 0.22), .bone_clearance_mm = 2.0, .thickness_out = 0.0156, .thickness_in = 0.0068, .edge_thick = 0.0018, .t_mtj0 = 0.035, .t_mtj1 = 0.93, .mtj_feather = 0.06, .peak_v = 0.44, .fascicle_grooves = 3, .nu = 14, .nv = 18, .color_tone = 0.56, .epimysium = 0.14 },
                .{ .name = "deltoid_lateral", .origin_curve = crv(.{ off1(lerpV(anc.clavicle_curve[si][5], clav_ac, 0.65), f.ua_lat, 0.003 * k), off1(clav_ac, f.ua_lat, 0.004 * k), off1(acro, f.ua_lat, 0.005 * k), off1(lerpV(acro, anc.scapula_spine[si][3], 0.50), f.ua_lat, 0.005 * k), off1(anc.scapula_spine[si][3], f.ua_lat, 0.004 * k), off1(lerpV(anc.scapula_spine[si][3], anc.scapula_spine[si][2], 0.30), f.ua_lat, 0.003 * k) }), .insert_curve = crv(.{ dt_ant, dt_tip, dt_post }), .mid_curve = crv(.{ off3(gt, f.ua_lat, 0.019 * k, f.ua_ant, 0.019 * k, f.ua_down, 0.033 * k), off3(gt, f.ua_lat, 0.0245 * k, f.ua_ant, 0.012 * k, f.ua_down, 0.036 * k), off3(gt, f.ua_lat, 0.0265 * k, f.ua_ant, 0.004 * k, f.ua_down, 0.038 * k), off3(gt, f.ua_lat, 0.0265 * k, f.ua_post, 0.004 * k, f.ua_down, 0.038 * k), off3(gt, f.ua_lat, 0.0235 * k, f.ua_post, 0.013 * k, f.ua_down, 0.036 * k), off3(gt, f.ua_lat, 0.0185 * k, f.ua_post, 0.020 * k, f.ua_down, 0.033 * k) }), .outward_hint = mixDir(f.ua_lat, 0.95, f.ua_up, 0.24), .bone_clearance_mm = 2.2, .thickness_out = 0.0184, .thickness_in = 0.0072, .edge_thick = 0.0020, .t_mtj0 = 0.04, .t_mtj1 = 0.93, .mtj_feather = 0.06, .mtj1_center_boost = 0.018, .peak_v = 0.42, .fascicle_grooves = 4, .nu = 16, .nv = 18, .color_tone = 0.62, .epimysium = 0.15 },
                .{ .name = "deltoid_posterior", .origin_curve = crv(&d_post_orig), .insert_curve = crv(.{ dt_tip, dt_post, dt_post_hi }), .mid_curve = crv(.{ off2(lerpV(d_post_orig[0], dt_tip, 0.48), f.ua_post, 0.010 * k, f.ua_lat, 0.022 * k), off2(lerpV(d_post_orig[1], dt_post, 0.48), f.ua_post, 0.016 * k, f.ua_lat, 0.020 * k), off2(lerpV(d_post_orig[2], dt_post, 0.48), f.ua_post, 0.020 * k, f.ua_lat, 0.016 * k), off2(lerpV(d_post_orig[3], dt_post_hi, 0.48), f.ua_post, 0.021 * k, f.ua_lat, 0.010 * k), off2(lerpV(d_post_orig[4], dt_post_hi, 0.48), f.ua_post, 0.018 * k, f.ua_lat, 0.005 * k) }), .outward_hint = mixDir3(f.ua_post, 0.72, f.ua_lat, 0.66, f.ua_up, 0.18), .bone_clearance_mm = 2.0, .thickness_out = 0.0156, .thickness_in = 0.0068, .edge_thick = 0.0018, .t_mtj0 = 0.04, .t_mtj1 = 0.93, .mtj_feather = 0.06, .peak_v = 0.45, .fascicle_grooves = 3, .nu = 14, .nv = 18, .color_tone = 0.52, .epimysium = 0.14 },
            });
        }

        {
            const flat_seam: f32 = 0.28;
            try s_arm.withDrape(&arm_deep, 0.85).addSculptedList(&.{
                .{ .name = "biceps_long", .origin = anc.glenoid_sup[si], .insert = anc.radial_tub[si], .waypoints = wp(.{ off1(anc.bicipital_groove[si], f.ua_ant, 0.004 * k), off2(h1, f.ua_ant, 0.022 * k, f.ua_lat, 0.0090 * k), off2(h2, f.ua_ant, 0.025 * k, f.ua_lat, 0.0092 * k), off2(h3, f.ua_ant, 0.022 * k, f.ua_lat, 0.0046 * k), off2(lerpV(f.elbow_mid, anc.radial_tub[si], 0.28), f.ua_ant, 0.0096 * k, f.ua_lat, 0.0008 * k) }), .outward_hint = mixDir(f.ua_ant, 0.90, f.ua_lat, 0.40), .origin_part = torso_mask, .wrap_part = f.sh_wrap_mask, .bone_clearance_mm = 1.7, .tendon_r0 = 0.0034, .tendon_r1 = 0.0035, .tendon_flat0 = 0.78, .tendon_flat1 = 0.48, .belly_w = 0.0168, .belly_h_out = 0.0176, .belly_h_in = 0.0102, .t_mtj0 = 0.21, .t_mtj1 = 0.80, .mtj_feather = 0.11, .peak_t = 0.52, .flatten_left = if (side < 0.0) flat_seam else 0.0, .flatten_right = if (side > 0.0) flat_seam else 0.0, .n_stations = 24, .n_radial = 16, .color_tone = 0.64, .epimysium = 0.12, .vol_ratio = f.vol_biceps, .record_tendon = .biceps_distal },
                .{ .name = "biceps_short", .origin = anc.coracoid[si], .insert = anc.radial_tub[si], .waypoints = wp(.{ off2(lerpV(anc.coracoid[si], h1, 0.52), f.ua_ant, 0.0155 * k, f.ua_med, 0.0115 * k), off2(h2, f.ua_ant, 0.0245 * k, f.ua_med, 0.0085 * k), off2(h3, f.ua_ant, 0.0218 * k, f.ua_med, 0.0044 * k), off2(lerpV(f.elbow_mid, anc.radial_tub[si], 0.28), f.ua_ant, 0.0094 * k, f.ua_med, 0.0006 * k) }), .outward_hint = mixDir(f.ua_ant, 0.90, f.ua_med, 0.38), .origin_part = torso_mask, .wrap_part = f.sh_wrap_mask, .bone_clearance_mm = 1.7, .tendon_r0 = 0.0040, .tendon_r1 = 0.0033, .tendon_flat0 = 0.68, .tendon_flat1 = 0.48, .belly_w = 0.0166, .belly_h_out = 0.0172, .belly_h_in = 0.0102, .t_mtj0 = 0.14, .t_mtj1 = 0.80, .mtj_feather = 0.11, .mtj_v_skew = 0.04, .peak_t = 0.50, .flatten_left = if (side > 0.0) flat_seam else 0.0, .flatten_right = if (side < 0.0) flat_seam else 0.0, .n_stations = 24, .n_radial = 16, .color_tone = 0.58, .epimysium = 0.12, .vol_ratio = f.vol_biceps },
                .{ .name = "triceps_long", .origin = anc.glenoid_inf[si], .insert = anc.olecranon[si], .waypoints = wp(.{ off2(h1, f.ua_post, 0.0195 * k, f.ua_med, 0.0115 * k), off2(h2, f.ua_post, 0.0215 * k, f.ua_med, 0.0105 * k), off2(h3, f.ua_post, 0.0125 * k, f.ua_med, 0.0068 * k), off2(h4, f.ua_post, 0.0085 * k, f.ua_med, 0.0022 * k) }), .outward_hint = mixDir(f.ua_post, 0.86, f.ua_med, 0.50), .origin_part = torso_mask, .wrap_part = f.sh_wrap_mask, .bone_clearance_mm = 1.8, .tendon_r0 = 0.0054, .tendon_r1 = 0.0064, .tendon_flat0 = 0.60, .tendon_flat1 = 0.38, .belly_w = 0.0188, .belly_h_out = 0.0184, .belly_h_in = 0.0108, .t_mtj0 = 0.12, .t_mtj1 = 0.60, .mtj_feather = 0.13, .mtj_v_skew = 0.08, .peak_t = 0.44, .n_stations = 24, .n_radial = 16, .color_tone = 0.46, .epimysium = 0.16, .bio = bio_triceps_long, .vol_ratio = f.vol_triceps },
                .{ .name = "triceps_lateral", .origin = off2(h0, f.ua_post, 0.008 * k, f.ua_lat, 0.006 * k), .insert = anc.olecranon[si], .waypoints = wp(.{ off2(h1, f.ua_post, 0.0185 * k, f.ua_lat, 0.0165 * k), off2(h2, f.ua_post, 0.0208 * k, f.ua_lat, 0.0132 * k), off2(h3, f.ua_post, 0.0120 * k, f.ua_lat, 0.0068 * k), off2(h4, f.ua_post, 0.0085 * k, f.ua_lat, 0.0020 * k) }), .outward_hint = mixDir(f.ua_post, 0.75, f.ua_lat, 0.66), .bone_clearance_mm = 1.8, .tendon_r0 = 0.0056, .tendon_r1 = 0.0062, .tendon_flat0 = 0.56, .tendon_flat1 = 0.38, .belly_w = 0.0190, .belly_h_out = 0.0182, .belly_h_in = 0.0104, .t_mtj0 = 0.09, .t_mtj1 = 0.56, .mtj_feather = 0.13, .mtj_v_skew = 0.09, .peak_t = 0.35, .pennation = .unipennate, .n_stations = 24, .n_radial = 16, .color_tone = 0.56, .epimysium = 0.16, .vol_ratio = f.vol_triceps },
            });

            try s_arm.withBio(bio_forearm).addSheet(.{ .name = "anconeus", .origin_curve = crv(.{ off2(anc.hum_lat_epi[si], f.ua_post, 0.004 * k, f.ua_up, 0.003 * k), off1(anc.hum_lat_epi[si], f.ua_post, 0.005 * k), off2(anc.hum_lat_epi[si], f.ua_post, 0.004 * k, f.ua_down, 0.004 * k) }), .insert_curve = crv(.{ off2(anc.olecranon[si], f.ua_lat, 0.006 * k, f.ua_down, 0.006 * k), off2(us[0], f.ua_post, 0.004 * k, f.ua_down, 0.012 * k), off1(lerpV(us[0], us[1], 0.42), f.ua_post, 0.003 * k), off1(lerpV(us[0], us[1], 0.72), f.ua_post, 0.002 * k) }), .mid_bias = f.ua_post.mul(0.0042 * k).add(f.ua_lat.mul(0.0032 * k)), .outward_hint = mixDir(f.ua_post, 0.84, f.ua_lat, 0.54), .bone_clearance_mm = 1.4, .thickness_out = 0.0068, .thickness_in = 0.0038, .edge_thick = 0.0014, .t_mtj0 = 0.09, .t_mtj1 = 0.91, .mtj_feather = 0.08, .peak_v = 0.48, .fascicle_grooves = 2, .nu = 8, .nv = 10, .color_tone = 0.50, .epimysium = 0.14 });
        }

        {
            const d0 = hr.digits[0];
            const d1 = hr.digits[1];
            const d2 = hr.digits[2];
            const d3 = hr.digits[3];
            const fa_items = [_]ms.SculptedSpec{
                .{ .name = "brachioradialis", .origin = off1(anc.hum_lat_supra[si], f.ua_up, 0.002 * k), .insert = off1(r_sty, f.fa_down, -0.008 * k), .waypoints = wp(.{ off3(anc.hum_lat_epi[si], f.ua_lat, 0.0056 * k, f.ua_ant, 0.0086 * k, f.ua_down, 0.006 * k), off2(rs[1], f.fa_mid_rad, 0.0144 * k, f.hand_dors, 0.0024 * k), off2(rs[2], f.hand_rad, 0.0098 * k, f.hand_dors, 0.0028 * k), off2(rs[3], f.hand_rad, 0.0054 * k, f.hand_dors, 0.0014 * k), off2(rs[4], f.hand_rad, 0.0036 * k, f.hand_dors, 0.0008 * k) }), .outward_hint = f.fa_mid_rad, .insert_part = f.arm_mask, .wrap_part = f.arm_mask, .bone_clearance_mm = 1.4, .tendon_r0 = 0.0044, .tendon_r1 = 0.0020, .tendon_flat0 = 0.50, .tendon_flat1 = 0.48, .belly_w = 0.0162, .belly_h_out = 0.0144, .belly_h_in = 0.0078, .t_mtj0 = 0.06, .t_mtj1 = 0.56, .mtj_feather = 0.11, .peak_t = 0.35, .flatten_left = 0.24, .flatten_right = 0.24, .twist_deg = side * 28.0, .n_stations = 24, .n_radial = 16, .color_tone = 0.66, .epimysium = 0.14 },
                .{ .name = "ecrl", .origin = lerpV(anc.hum_lat_supra[si], anc.hum_lat_epi[si], 0.52), .insert = off2(d0.mc_base, hr.h_dors, 0.0032 * hw, hr.h_rad, 0.0014 * hw), .waypoints = wp(.{ off2(anc.hum_lat_epi[si], f.ua_lat, 0.0108 * k, f.ua_ant, 0.0032 * k), off2(rs[1], f.hand_dors, 0.0124 * k, f.hand_rad, 0.0078 * k), off2(rs[3], f.hand_dors, 0.0056 * k, f.hand_rad, 0.0048 * k), off2(rs[4], f.hand_dors, 0.0034 * k, f.hand_rad, 0.0034 * k), off2(hr.comp2_ecrl_ecrb, hr.h_rad, 0.0018 * hw, hr.h_dors, 0.0006 * hw) }), .outward_hint = mixDir(f.hand_dors, 0.75, f.hand_rad, 0.65), .bone_clearance_mm = 1.2, .tendon_r0 = 0.0046, .tendon_r1 = 0.0017, .tendon_flat0 = 0.56, .tendon_flat1 = 0.46, .belly_w = 0.0130, .belly_h_out = 0.0114, .belly_h_in = 0.0068, .t_mtj0 = 0.07, .t_mtj1 = 0.52, .peak_t = 0.30, .flatten_left = 0.28, .flatten_right = 0.28, .n_stations = 24, .n_radial = 14, .color_tone = 0.56, .epimysium = 0.16 },
                .{ .name = "ecrb", .origin = anc.hum_lat_epi[si], .insert = off2(d1.mc_base, hr.h_dors, 0.0034 * hw, hr.h_rad, 0.0010 * hw), .waypoints = wp(.{ off2(rs[0], f.hand_dors, 0.0116 * k, f.hand_rad, 0.0028 * k), off2(rs[1], f.hand_dors, 0.0128 * k, f.hand_rad, 0.0036 * k), off2(rs[3], f.hand_dors, 0.0056 * k, f.hand_rad, 0.0020 * k), off2(rs[4], f.hand_dors, 0.0032 * k, f.hand_rad, 0.0012 * k), off2(hr.comp2_ecrl_ecrb, hr.h_uln, 0.0016 * hw, hr.h_dors, 0.0006 * hw) }), .outward_hint = mixDir(f.hand_dors, 0.90, f.hand_rad, 0.42), .bone_clearance_mm = 1.2, .tendon_r0 = 0.0044, .tendon_r1 = 0.0017, .tendon_flat0 = 0.56, .tendon_flat1 = 0.44, .belly_w = 0.0122, .belly_h_out = 0.0106, .belly_h_in = 0.0064, .t_mtj0 = 0.09, .t_mtj1 = 0.55, .peak_t = 0.30, .flatten_left = 0.28, .flatten_right = 0.28, .n_stations = 24, .n_radial = 14, .color_tone = 0.48, .epimysium = 0.16 },
                .{ .name = "pronator_teres", .origin = off2(anc.hum_med_epi[si], f.ua_ant, 0.0035 * k, f.ua_up, 0.0025 * k), .insert = rs[2], .waypoints = wp(.{ off2(lerpV(anc.hum_med_epi[si], rs[1], 0.44), f.ua_ant, 0.0124 * k, f.hand_palm, 0.0026 * k), off2(lerpV(rs[1], rs[2], 0.40), f.hand_rad, 0.0088 * k, f.hand_palm, 0.0034 * k) }), .outward_hint = mixDir(f.ua_ant, 0.75, f.hand_palm, 0.66), .insert_part = f.arm_mask, .wrap_part = f.arm_mask, .clear_part1 = true, .bone_clearance_mm = 1.5, .tendon_r0 = 0.0052, .tendon_r1 = 0.0036, .tendon_flat0 = 0.56, .tendon_flat1 = 0.50, .belly_w = 0.0162, .belly_h_out = 0.0124, .belly_h_in = 0.0078, .t_mtj0 = 0.08, .t_mtj1 = 0.84, .peak_t = 0.42, .flatten_left = 0.24, .flatten_right = 0.24, .n_stations = 18, .n_radial = 14, .color_tone = 0.60, .epimysium = 0.14 },
                .{ .name = "fcr", .origin = anc.hum_med_epi[si], .insert = off1(d0.mc_base, hr.h_palm, 0.0036 * hw), .waypoints = wp(.{ off2(lerpV(anc.hum_med_epi[si], rs[1], 0.35), f.fa_mid_flex, 0.0130 * k, f.hand_rad, 0.0035 * k), off2(lerpV(us[1], rs[1], 0.62), f.hand_palm, 0.0124 * k, f.hand_rad, 0.0044 * k), off2(lerpV(us[3], rs[3], 0.72), f.hand_palm, 0.0040 * k, f.hand_rad, 0.0046 * k), off2(lerpV(us[4], rs[4], 0.78), f.hand_palm, 0.0022 * k, f.hand_rad, 0.0030 * k), off2(hr.scaphoid_tub, hr.h_palm, 0.0008 * hw, hr.h_uln, 0.0020 * hw) }), .outward_hint = mixDir(f.hand_palm, 0.84, f.hand_rad, 0.54), .bone_clearance_mm = 1.2, .tendon_r0 = 0.0044, .tendon_r1 = 0.0020, .tendon_flat0 = 0.60, .tendon_flat1 = 0.54, .belly_w = 0.0134, .belly_h_out = 0.0114, .belly_h_in = 0.0068, .t_mtj0 = 0.08, .t_mtj1 = 0.55, .peak_t = 0.30, .flatten_left = 0.28, .flatten_right = 0.28, .n_stations = 24, .n_radial = 14, .color_tone = 0.52, .epimysium = 0.18, .drape_surface = &arm_deep, .drape_clearance_mm = 0.60, .record_tendon = .wrist_flexor },
                .{ .name = "palmaris_longus", .origin = anc.hum_med_epi[si], .insert = off2(hr.carpal_tunnel_c, hr.h_dist, 0.005 * hsl, hr.h_palm, 0.0014 * hw), .waypoints = wp(.{ off2(lerpV(us[1], rs[1], 0.48), f.hand_palm, 0.0138 * k, f.hand_rad, 0.001 * k), off1(lerpV(us[2], rs[2], 0.50), f.hand_palm, 0.0094 * k), off1(lerpV(us[3], rs[3], 0.52), f.hand_palm, 0.0042 * k), off1(lerpV(us[4], rs[4], 0.52), f.hand_palm, 0.0024 * k), off1(hr.carpal_tunnel_c, hr.h_palm, 0.0018 * hw) }), .outward_hint = f.hand_palm, .bone_clearance_mm = 1.3, .tendon_r0 = 0.0036, .tendon_r1 = 0.0017, .tendon_flat0 = 0.60, .tendon_flat1 = 0.46, .belly_w = 0.0094, .belly_h_out = 0.0082, .belly_h_in = 0.0052, .t_mtj0 = 0.08, .t_mtj1 = 0.46, .peak_t = 0.28, .flatten_left = 0.22, .flatten_right = 0.22, .n_stations = 24, .n_radial = 12, .color_tone = 0.62, .epimysium = 0.20, .drape_surface = &arm_deep, .drape_clearance_mm = 0.60 },
                .{ .name = "fcu", .origin = off1(anc.hum_med_epi[si], f.ua_post, 0.003 * k), .insert = anc.pisiform[si], .waypoints = wp(.{ off2(us[0], f.hand_palm, 0.0102 * k, f.hand_uln, 0.0052 * k), off2(us[1], f.hand_palm, 0.0124 * k, f.hand_uln, 0.0046 * k), off2(us[2], f.hand_palm, 0.0088 * k, f.hand_uln, 0.0012 * k), off2(us[3], f.hand_palm, 0.0032 * k, f.hand_rad, 0.0038 * k), off2(us[4], f.hand_palm, 0.0022 * k, f.hand_rad, 0.0044 * k) }), .outward_hint = mixDir(f.hand_palm, 0.78, f.hand_uln, 0.62), .bone_clearance_mm = 1.2, .tendon_r0 = 0.0056, .tendon_r1 = 0.0021, .tendon_flat0 = 0.56, .tendon_flat1 = 0.56, .belly_w = 0.0160, .belly_h_out = 0.0130, .belly_h_in = 0.0078, .t_mtj0 = 0.07, .t_mtj1 = 0.72, .peak_t = 0.34, .flatten_left = 0.26, .flatten_right = 0.26, .n_stations = 26, .n_radial = 14, .color_tone = 0.44, .epimysium = 0.16 },
                .{ .name = "extensor_digitorum_main", .origin = anc.hum_lat_epi[si], .insert = off1(d1.mc_head, d1.mc_dors, d1.r_mc * 1.45), .waypoints = wp(.{ off1(lerpV(rs[1], us[1], 0.46), f.fa_mid_ext, 0.0146 * k), off1(lerpV(rs[2], us[2], 0.46), f.hand_dors, 0.0114 * k), off1(lerpV(rs[3], us[3], 0.46), f.hand_dors, 0.0056 * k), off1(hr.comp4_edc_eip, hr.h_rad, 0.0008 * hw), off1(d1.mc_mid, d1.mc_dors, d1.r_mc + 0.0012 * hw) }), .outward_hint = f.hand_dors, .bone_clearance_mm = 1.1, .tendon_r0 = 0.0050, .tendon_r1 = 0.0018, .tendon_flat0 = 0.56, .tendon_flat1 = 0.46, .belly_w = 0.0154, .belly_h_out = 0.0126, .belly_h_in = 0.0072, .t_mtj0 = 0.07, .t_mtj1 = 0.48, .peak_t = 0.30, .pennation = .bipennate, .lobe_grooves = 2, .flatten_left = 0.26, .flatten_right = 0.26, .n_stations = 28, .n_radial = 16, .color_tone = 0.54, .epimysium = 0.16 },
                .{ .name = "extensor_digitorum_index", .origin = anc.hum_lat_epi[si], .insert = off1(d0.mc_head, d0.mc_dors, d0.r_mc * 1.45), .waypoints = wp(.{ off2(lerpV(rs[1], us[1], 0.36), f.hand_dors, 0.0130 * k, f.hand_rad, 0.0034 * k), off2(lerpV(rs[3], us[3], 0.38), f.hand_dors, 0.0054 * k, f.hand_rad, 0.0020 * k), off1(hr.comp4_edc_eip, hr.h_rad, 0.0032 * hw), off1(d0.mc_mid, d0.mc_dors, d0.r_mc + 0.0012 * hw) }), .outward_hint = mixDir(f.hand_dors, 0.92, f.hand_rad, 0.38), .bone_clearance_mm = 1.1, .tendon_r0 = 0.0030, .tendon_r1 = 0.0017, .tendon_flat0 = 0.55, .tendon_flat1 = 0.44, .belly_w = 0.0072, .belly_h_out = 0.0062, .belly_h_in = 0.0044, .t_mtj0 = 0.10, .t_mtj1 = 0.45, .peak_t = 0.30, .n_stations = 26, .n_radial = 10, .color_tone = 0.58, .epimysium = 0.16 },
                .{ .name = "extensor_digitorum_ring", .origin = anc.hum_lat_epi[si], .insert = off1(d2.mc_head, d2.mc_dors, d2.r_mc * 1.45), .waypoints = wp(.{ off2(lerpV(rs[1], us[1], 0.56), f.hand_dors, 0.0130 * k, f.hand_uln, 0.0034 * k), off2(lerpV(rs[3], us[3], 0.54), f.hand_dors, 0.0054 * k, f.hand_uln, 0.0018 * k), off1(hr.comp4_edc_eip, hr.h_uln, 0.0020 * hw), off1(d2.mc_mid, d2.mc_dors, d2.r_mc + 0.0012 * hw) }), .outward_hint = mixDir(f.hand_dors, 0.92, f.hand_uln, 0.38), .bone_clearance_mm = 1.1, .tendon_r0 = 0.0030, .tendon_r1 = 0.0017, .tendon_flat0 = 0.55, .tendon_flat1 = 0.44, .belly_w = 0.0072, .belly_h_out = 0.0062, .belly_h_in = 0.0044, .t_mtj0 = 0.10, .t_mtj1 = 0.45, .peak_t = 0.30, .n_stations = 26, .n_radial = 10, .color_tone = 0.50, .epimysium = 0.16 },
                .{ .name = "extensor_indicis", .origin = off1(lerpV(us[2], us[3], 0.35), f.hand_dors, 0.003 * k), .insert = off2(d0.mc_head, d0.mc_dors, d0.r_mc * 1.40, hr.h_uln, 0.0022 * hw), .waypoints = wp(.{ off1(lerpV(rs[3], us[3], 0.56), f.hand_dors, 0.0048 * k), off2(hr.comp4_edc_eip, hr.h_rad, 0.0018 * hw, hr.h_dors, -0.0004 * hw), off2(d0.mc_mid, d0.mc_dors, d0.r_mc + 0.0010 * hw, hr.h_uln, 0.0022 * hw) }), .outward_hint = f.hand_dors, .bone_clearance_mm = 1.0, .tendon_r0 = 0.0024, .tendon_r1 = 0.0013, .tendon_flat0 = 0.50, .tendon_flat1 = 0.42, .belly_w = 0.0050, .belly_h_out = 0.0034, .belly_h_in = 0.0026, .t_mtj0 = 0.08, .t_mtj1 = 0.36, .peak_t = 0.26, .n_stations = 20, .n_radial = 8, .color_tone = 0.46, .epimysium = 0.14 },
                .{ .name = "extensor_digiti_minimi", .origin = off1(anc.hum_lat_epi[si], f.ua_post, 0.002 * k), .insert = off1(d3.mc_head, d3.mc_dors, d3.r_mc * 1.45), .waypoints = wp(.{ off2(lerpV(rs[1], us[1], 0.68), f.hand_dors, 0.0114 * k, f.hand_uln, 0.0064 * k), off2(lerpV(rs[3], us[3], 0.78), f.hand_dors, 0.0054 * k, f.hand_uln, 0.0036 * k), hr.comp5_edm, off1(d3.mc_mid, d3.mc_dors, d3.r_mc + 0.0012 * hw) }), .outward_hint = mixDir(f.hand_dors, 0.84, f.hand_uln, 0.54), .bone_clearance_mm = 1.1, .tendon_r0 = 0.0028, .tendon_r1 = 0.0016, .tendon_flat0 = 0.55, .tendon_flat1 = 0.44, .belly_w = 0.0070, .belly_h_out = 0.0062, .belly_h_in = 0.0044, .t_mtj0 = 0.10, .t_mtj1 = 0.46, .peak_t = 0.30, .n_stations = 26, .n_radial = 10, .color_tone = 0.46, .epimysium = 0.16 },
                .{ .name = "ecu", .origin = off1(anc.hum_lat_epi[si], f.ua_post, 0.004 * k), .insert = off2(d3.mc_base, hr.h_dors, 0.0024 * hw, hr.h_uln, 0.0026 * hw), .waypoints = wp(.{ off2(us[1], f.hand_dors, 0.0118 * k, f.hand_uln, 0.0046 * k), off2(us[2], f.hand_dors, 0.0092 * k, f.hand_uln, 0.0022 * k), off2(us[3], f.hand_dors, 0.0038 * k, f.hand_rad, 0.0028 * k), off2(us[4], f.hand_dors, 0.0032 * k, f.hand_rad, 0.0032 * k), hr.comp6_ecu }), .outward_hint = mixDir(f.hand_dors, 0.78, f.hand_uln, 0.62), .bone_clearance_mm = 1.1, .tendon_r0 = 0.0048, .tendon_r1 = 0.0018, .tendon_flat0 = 0.56, .tendon_flat1 = 0.50, .belly_w = 0.0136, .belly_h_out = 0.0116, .belly_h_in = 0.0070, .t_mtj0 = 0.08, .t_mtj1 = 0.62, .peak_t = 0.32, .flatten_left = 0.26, .flatten_right = 0.26, .n_stations = 26, .n_radial = 14, .color_tone = 0.42, .epimysium = 0.18 },
                .{ .name = "abductor_pollicis_longus", .origin = off1(lerpV(rs[1], us[1], 0.42), f.hand_dors, 0.005 * k), .insert = off2(hr.th_base, hr.h_rad, 0.0035 * hw, hr.h_palm, 0.0012 * hw), .waypoints = wp(.{ off2(rs[2], f.hand_dors, 0.0082 * k, f.hand_rad, 0.0036 * k), off2(rs[3], f.hand_dors, 0.0062 * k, f.hand_rad, 0.0066 * k), off2(rs[4], f.hand_dors, 0.0028 * k, f.hand_rad, 0.0068 * k), off1(hr.comp1_apl_epb, hr.h_palm, 0.0014 * hw) }), .outward_hint = mixDir(f.hand_dors, 0.55, f.hand_rad, 0.84), .bone_clearance_mm = 1.0, .tendon_r0 = 0.0032, .tendon_r1 = 0.0017, .tendon_flat0 = 0.50, .tendon_flat1 = 0.48, .belly_w = 0.0076, .belly_h_out = 0.0052, .belly_h_in = 0.0036, .t_mtj0 = 0.12, .t_mtj1 = 0.56, .mtj_feather = 0.12, .peak_t = 0.36, .n_stations = 22, .n_radial = 12, .color_tone = 0.62, .epimysium = 0.14 },
                .{ .name = "extensor_pollicis_brevis", .origin = off1(lerpV(rs[2], rs[3], 0.25), f.hand_dors, 0.004 * k), .insert = off2(hr.th_p_base, hr.th_p_dors, 0.0045 * hw, hr.th_rad, 0.0010 * hw), .waypoints = wp(.{ off2(rs[3], f.hand_dors, 0.0066 * k, f.hand_rad, 0.0054 * k), off1(hr.comp1_apl_epb, hr.h_dors, 0.0016 * hw), off2(hr.th_base, hr.th_dors, 0.0056 * hw, hr.th_rad, 0.0024 * hw), off2(hr.th_mc_mid, hr.th_dors, 0.0054 * hw, hr.th_rad, 0.0020 * hw), off2(hr.th_mcp, hr.th_dors, 0.0058 * hw, hr.th_rad, 0.0014 * hw) }), .outward_hint = mixDir(hr.th_dors, 0.70, hr.h_rad, 0.70), .bone_clearance_mm = 1.0, .tendon_r0 = 0.0026, .tendon_r1 = 0.0016, .tendon_flat0 = 0.50, .tendon_flat1 = 0.46, .belly_w = 0.0058, .belly_h_out = 0.0040, .belly_h_in = 0.0028, .t_mtj0 = 0.09, .t_mtj1 = 0.34, .mtj_feather = 0.09, .peak_t = 0.22, .n_stations = 24, .n_radial = 10, .color_tone = 0.66, .epimysium = 0.14 },
                .{ .name = "extensor_pollicis_longus", .origin = off1(lerpV(us[1], us[2], 0.55), f.hand_dors, 0.004 * k), .insert = off1(hr.th_d_base, hr.th_d_dors, 0.0040 * hw), .waypoints = wp(.{ off1(lerpV(rs[2], us[2], 0.55), f.hand_dors, 0.0068 * k), off1(hr.comp3_epl, hr.h_dors, 0.0012 * hw), off2(lerpV(hr.comp3_epl, hr.th_mc_mid, 0.52), hr.h_dors, 0.0046 * hw, hr.h_rad, 0.0010 * hw), off2(hr.th_mcp, hr.th_dors, 0.0066 * hw, hr.th_uln, 0.0016 * hw), off1(hr.th_p_mid, hr.th_p_dors, 0.0050 * hw), off1(hr.th_ip, hr.th_p_dors, 0.0044 * hw) }), .outward_hint = mixDir(hr.h_dors, 0.84, hr.th_dors, 0.54), .bone_clearance_mm = 1.0, .tendon_r0 = 0.0026, .tendon_r1 = 0.0017, .tendon_flat0 = 0.52, .tendon_flat1 = 0.46, .belly_w = 0.0056, .belly_h_out = 0.0038, .belly_h_in = 0.0028, .t_mtj0 = 0.08, .t_mtj1 = 0.27, .mtj_feather = 0.08, .peak_t = 0.17, .n_stations = 28, .n_radial = 10, .color_tone = 0.56, .epimysium = 0.14 },
            };
            try s_fa.addSculptedList(&fa_items);
        }

        {
            const d_ext_prox = [4][]const u8{ "extensor_hood_index", "extensor_hood_middle", "extensor_hood_ring", "extensor_hood_pinky" };
            const d_ext_dist = [4][]const u8{ "extensor_terminal_index", "extensor_terminal_middle", "extensor_terminal_ring", "extensor_terminal_pinky" };
            for (0..4) |di| {
                const dg = hr.digits[di];
                const is_pk = (di == 3);
                const w_mc = (if (is_pk) @as(f32, 0.0014) else 0.0017) * hw;
                const w_hood = (if (is_pk) @as(f32, 0.0024) else 0.0030) * hw;
                const w_pip = (if (is_pk) @as(f32, 0.0015) else 0.0018) * hw;
                const w_dip = (if (is_pk) @as(f32, 0.0011) else 0.0013) * hw;
                try s_hand_rib.addRibbonList(&.{
                    .{ .name = d_ext_prox[di], .p0 = off1(lerpV(dg.mc_mid, dg.mc_head, 0.45), dg.mc_dors, dg.r_mc + 0.0012 * hw), .pm = off1(lerpV(dg.mc_head, dg.p_base, 0.42), dg.p_dors, dg.r_mc * 1.48 + 0.0012 * hw), .p1 = off1(dg.pip, dg.p_dors, dg.r_p * 1.25 + 0.0008 * hw), .lat_dir = hr.h_rad, .outward_hint = mixDir(dg.mc_dors, 0.45, dg.p_dors, 0.55), .w0 = w_mc, .wm = w_hood, .w1 = w_pip, .thickness = 0.0013, .snap_origin = false, .snap_insert = false, .bone_clearance_mm = 0.85 },
                    .{ .name = d_ext_dist[di], .p0 = off1(dg.p_mid, dg.p_dors, dg.r_p * 1.10 + 0.0008 * hw), .pm = off1(dg.m_mid, dg.m_dors, dg.r_p * 0.96 + 0.0007 * hw), .p1 = off1(dg.d_base, dg.d_dors, dg.r_p * 0.85), .lat_dir = hr.h_rad, .outward_hint = mixDir(dg.m_dors, 0.65, dg.d_dors, 0.35), .w0 = w_pip * 1.05, .wm = w_dip * 1.15, .w1 = w_dip, .thickness = 0.0011, .snap_origin = false, .snap_insert = true, .bone_clearance_mm = 0.75 },
                });
            }
            try s_hand_rib.addRibbon(.{ .name = "extensor_hood_thumb", .p0 = off1(hr.th_mcp, hr.th_dors, 0.0058 * hw), .pm = off1(hr.th_p_mid, hr.th_p_dors, 0.0046 * hw), .p1 = off1(hr.th_d_base, hr.th_d_dors, 0.0036 * hw), .lat_dir = hr.th_rad, .outward_hint = mixDir(hr.th_p_dors, 0.65, hr.th_d_dors, 0.35), .w0 = 0.0024 * hw, .wm = 0.0020 * hw, .w1 = 0.0015 * hw, .thickness = 0.0013, .snap_origin = false, .snap_insert = true, .bone_clearance_mm = 0.75 });

            const d0 = hr.digits[0];
            const d3 = hr.digits[3];
            const fdi_ins = off2(d0.p_base, hr.h_rad, d0.r_p * 1.20, hr.h_dors, 0.0008 * hw);
            const dio_names = [3][]const u8{ "dorsal_interosseous_2", "dorsal_interosseous_3", "dorsal_interosseous_4" };
            try s_hand.addSculptedList(&.{
                .{ .name = "first_dorsal_interosseous_rad", .origin = off1(lerpV(hr.th_base, hr.th_mc_mid, 0.38), hr.th_uln, 0.0036 * hw), .insert = fdi_ins, .waypoints = wp(.{ off1(lerpV(hr.th_mc_mid, d0.mc_mid, 0.48), hr.h_dors, 0.0020 * hw), off1(lerpV(hr.th_mcp, d0.mc_head, 0.62), hr.h_dors, 0.0018 * hw) }), .outward_hint = mixDir(hr.h_dors, 0.88, hr.h_rad, 0.46), .bone_clearance_mm = 0.85, .tendon_r0 = 0.0028, .tendon_r1 = 0.0018, .tendon_flat0 = 0.56, .tendon_flat1 = 0.52, .belly_w = 0.0072, .belly_h_out = 0.0044, .belly_h_in = 0.0034, .t_mtj0 = 0.06, .t_mtj1 = 0.86, .peak_t = 0.46, .pennation = .bipennate, .n_stations = 16, .n_radial = 14, .color_tone = 0.46, .epimysium = 0.12 },
                .{ .name = "first_dorsal_interosseous_uln", .origin = off2(d0.mc_base, hr.h_rad, 0.0032 * hw, hr.h_dors, 0.0010 * hw), .insert = fdi_ins, .waypoints = wp(.{ off2(d0.mc_mid, hr.h_rad, 0.0048 * hw, hr.h_dors, 0.0024 * hw), off2(lerpV(d0.mc_mid, d0.mc_head, 0.72), hr.h_rad, 0.0052 * hw, hr.h_dors, 0.0020 * hw) }), .outward_hint = mixDir(hr.h_dors, 0.90, hr.h_rad, 0.42), .bone_clearance_mm = 0.85, .tendon_r0 = 0.0026, .tendon_r1 = 0.0016, .tendon_flat0 = 0.56, .tendon_flat1 = 0.52, .belly_w = 0.0062, .belly_h_out = 0.0044, .belly_h_in = 0.0034, .t_mtj0 = 0.06, .t_mtj1 = 0.86, .peak_t = 0.50, .pennation = .unipennate, .n_stations = 16, .n_radial = 12, .color_tone = 0.42, .epimysium = 0.12 },
            });
            for (0..3) |ii| {
                const da = hr.digits[ii];
                const db = hr.digits[ii + 1];
                const cleft_base = lerpV(da.mc_base, db.mc_base, 0.50);
                const cleft_mid = lerpV(da.mc_mid, db.mc_mid, 0.50);
                const cleft_head = lerpV(da.mc_head, db.mc_head, 0.50);
                const ins_pt = switch (ii) {
                    0 => off1(hr.digits[1].p_base, hr.h_rad, hr.digits[1].r_p * 1.15),
                    1 => off1(hr.digits[1].p_base, hr.h_uln, hr.digits[1].r_p * 1.15),
                    else => off1(hr.digits[2].p_base, hr.h_uln, hr.digits[2].r_p * 1.15),
                };
                try s_hand.addSculpted(.{ .name = dio_names[ii], .origin = cleft_base, .insert = ins_pt, .waypoints = wp(.{ off1(lerpV(cleft_base, cleft_mid, 0.65), hr.h_dors, 0.0010 * hw), off1(lerpV(cleft_mid, cleft_head, 0.55), hr.h_dors, 0.0008 * hw) }), .outward_hint = hr.h_dors, .wrap_bone = false, .bone_clearance_mm = 0.6, .tendon_r0 = 0.0022, .tendon_r1 = 0.0015, .tendon_flat0 = 0.60, .tendon_flat1 = 0.55, .belly_w = if (ii == 2) 0.0044 else 0.0048, .belly_h_out = 0.0042, .belly_h_in = 0.0042, .t_mtj0 = 0.08, .t_mtj1 = 0.84, .peak_t = 0.46, .pennation = .bipennate, .n_stations = 14, .n_radial = 10, .color_tone = 0.38, .epimysium = 0.10 });
            }

            try s_hand.addSculptedList(&.{
                .{ .name = "abductor_pollicis_brevis", .origin = off1(lerpV(hr.scaphoid_tub, hr.trapezium_ridge, 0.42), hr.h_palm, 0.0015 * hw), .insert = off2(hr.th_p_base, hr.th_rad, 0.0038 * hw, hr.th_palm, 0.0022 * hw), .waypoints = wp(.{ off2(hr.th_base, hr.h_palm, 0.0068 * hw, hr.h_rad, 0.0028 * hw), off2(hr.th_mc_mid, hr.h_palm, 0.0072 * hw, hr.h_rad, 0.0030 * hw), off2(lerpV(hr.th_mc_mid, hr.th_mcp, 0.70), hr.h_palm, 0.0048 * hw, hr.h_rad, 0.0022 * hw) }), .outward_hint = mixDir(hr.h_palm, 0.76, hr.h_rad, 0.65), .bone_clearance_mm = 1.0, .tendon_r0 = 0.0044, .tendon_r1 = 0.0024, .tendon_flat0 = 0.55, .tendon_flat1 = 0.56, .belly_w = 0.0106, .belly_h_out = 0.0072, .belly_h_in = 0.0050, .t_mtj0 = 0.06, .t_mtj1 = 0.88, .peak_t = 0.42, .n_stations = 18, .n_radial = 14, .color_tone = 0.60, .epimysium = 0.12 },
                .{ .name = "flexor_pollicis_brevis", .origin = off1(lerpV(hr.carpal_tunnel_c, hr.trapezium_ridge, 0.55), hr.h_palm, 0.0020 * hw), .insert = off2(hr.th_mcp, hr.th_palm, 0.0044 * hw, hr.th_uln, 0.0014 * hw), .waypoints = wp(.{ off1(lerpV(hr.carpal_tunnel_c, hr.th_mc_mid, 0.48), hr.h_palm, 0.0080 * hw), off1(lerpV(hr.th_mc_mid, d0.mc_mid, 0.28), hr.h_palm, 0.0068 * hw) }), .outward_hint = mixDir(hr.h_palm, 0.92, hr.h_rad, 0.36), .bone_clearance_mm = 1.0, .tendon_r0 = 0.0042, .tendon_r1 = 0.0024, .tendon_flat0 = 0.54, .tendon_flat1 = 0.56, .belly_w = 0.0100, .belly_h_out = 0.0070, .belly_h_in = 0.0048, .t_mtj0 = 0.06, .t_mtj1 = 0.88, .peak_t = 0.44, .n_stations = 18, .n_radial = 14, .color_tone = 0.54, .epimysium = 0.12 },
            });
            try s_hand.addSheet(.{ .name = "adductor_pollicis", .origin_curve = crv(.{ off1(hr.digits[1].mc_base, hr.h_palm, 0.0036 * hw), off1(hr.digits[1].mc_mid, hr.h_palm, 0.0038 * hw), off1(lerpV(hr.digits[1].mc_mid, hr.digits[1].mc_head, 0.72), hr.h_palm, 0.0036 * hw) }), .insert_curve = crv(.{ off2(hr.th_mcp, hr.th_uln, 0.0036 * hw, hr.th_palm, 0.0024 * hw), off2(hr.th_p_base, hr.th_uln, 0.0034 * hw, hr.th_palm, 0.0018 * hw) }), .mid_bias = hr.h_palm.mul(0.0032 * hw), .outward_hint = hr.h_palm, .bone_clearance_mm = 0.9, .thickness_out = 0.0048, .thickness_in = 0.0034, .edge_thick = 0.0012, .t_mtj0 = 0.06, .t_mtj1 = 0.88, .mtj_feather = 0.08, .peak_v = 0.46, .fascicle_grooves = 2, .nu = 8, .nv = 10, .color_tone = 0.44, .epimysium = 0.10 });
            try s_hand.addSculptedList(&.{
                .{ .name = "abductor_digiti_minimi", .origin = anc.pisiform[si], .insert = off1(d3.p_base, hr.h_uln, d3.r_p * 1.25), .waypoints = wp(.{ off2(d3.mc_base, hr.h_palm, 0.0050 * hw, hr.h_uln, 0.0044 * hw), off2(d3.mc_mid, hr.h_palm, 0.0056 * hw, hr.h_uln, 0.0050 * hw), off2(lerpV(d3.mc_mid, d3.mc_head, 0.72), hr.h_palm, 0.0040 * hw, hr.h_uln, 0.0036 * hw) }), .outward_hint = mixDir(hr.h_palm, 0.68, hr.h_uln, 0.73), .bone_clearance_mm = 1.0, .tendon_r0 = 0.0038, .tendon_r1 = 0.0020, .tendon_flat0 = 0.58, .tendon_flat1 = 0.54, .belly_w = 0.0076, .belly_h_out = 0.0062, .belly_h_in = 0.0042, .t_mtj0 = 0.06, .t_mtj1 = 0.88, .peak_t = 0.44, .n_stations = 18, .n_radial = 14, .color_tone = 0.50, .epimysium = 0.12 },
                .{ .name = "flexor_digiti_minimi_brevis", .origin = off1(hr.hook_of_hamate, hr.h_palm, 0.0012 * hw), .insert = off2(d3.p_base, hr.h_palm, d3.r_p * 1.20, hr.h_uln, 0.0016 * hw), .waypoints = wp(.{ off2(lerpV(hr.hook_of_hamate, d3.mc_mid, 0.52), hr.h_palm, 0.0064 * hw, hr.h_uln, 0.0012 * hw), off2(lerpV(d3.mc_mid, d3.mc_head, 0.62), hr.h_palm, 0.0054 * hw, hr.h_uln, 0.0010 * hw) }), .outward_hint = mixDir(hr.h_palm, 0.90, hr.h_uln, 0.42), .bone_clearance_mm = 1.0, .tendon_r0 = 0.0034, .tendon_r1 = 0.0018, .tendon_flat0 = 0.56, .tendon_flat1 = 0.54, .belly_w = 0.0066, .belly_h_out = 0.0056, .belly_h_in = 0.0038, .t_mtj0 = 0.06, .t_mtj1 = 0.88, .peak_t = 0.44, .n_stations = 16, .n_radial = 12, .color_tone = 0.46, .epimysium = 0.12 },
            });

            try s_hand_rib.addRibbonList(&.{
                .{ .name = "fpl_tendon_prox", .p0 = off2(hr.carpal_tunnel_c, hr.h_rad, 0.0046 * hw, hr.h_palm, 0.0014 * hw), .pm = off1(hr.th_mc_mid, hr.th_palm, 0.0054 * hw), .p1 = off1(hr.th_mcp, hr.th_palm, 0.0056 * hw), .lat_dir = hr.th_rad, .outward_hint = hr.th_palm, .w0 = 0.0018 * hw, .wm = 0.0018 * hw, .w1 = 0.0017 * hw, .thickness = 0.0018, .snap_origin = false, .snap_insert = false, .bone_clearance_mm = 0.90 },
                .{ .name = "fpl_tendon_dist", .p0 = off1(hr.th_mcp, hr.th_palm, 0.0052 * hw), .pm = off1(hr.th_p_mid, hr.th_p_dors, -0.0048 * hw), .p1 = off1(hr.th_d_base, hr.th_d_dors, -0.0038 * hw), .lat_dir = hr.th_rad, .outward_hint = hr.th_p_dors.mul(-1.0), .w0 = 0.0017 * hw, .wm = 0.0016 * hw, .w1 = 0.0014 * hw, .thickness = 0.0017, .snap_origin = false, .snap_insert = true, .bone_clearance_mm = 0.85 },
            });
            const d_flex_prox = [4][]const u8{ "flexor_tendon_palm_index", "flexor_tendon_palm_middle", "flexor_tendon_palm_ring", "flexor_tendon_palm_pinky" };
            const d_flex_dist = [4][]const u8{ "flexor_tendon_digit_index", "flexor_tendon_digit_middle", "flexor_tendon_digit_ring", "flexor_tendon_digit_pinky" };
            const ct_lat_off = [4]f32{ 0.0044, 0.0014, -0.0016, -0.0044 };
            for (0..4) |di| {
                const dg = hr.digits[di];
                const is_pk = (di == 3);
                const fw_p = (if (is_pk) @as(f32, 0.0016) else 0.0020) * hw;
                const fw_d = (if (is_pk) @as(f32, 0.0014) else 0.0017) * hw;
                try s_hand_rib.addRibbonList(&.{
                    .{ .name = d_flex_prox[di], .p0 = off2(hr.carpal_tunnel_c, hr.h_rad, ct_lat_off[di] * hw, hr.h_palm, 0.0014 * hw), .pm = off1(dg.mc_head, dg.mc_dors, -(dg.r_mc * 1.50 + 0.0024 * hw)), .p1 = off1(dg.pip, dg.p_dors, -(dg.r_p * 1.28 + 0.0012 * hw)), .lat_dir = hr.h_rad, .outward_hint = mixDir(hr.h_palm, 0.60, dg.p_dors, -0.40), .w0 = fw_p * 0.90, .wm = fw_p * 1.12, .w1 = fw_d * 1.05, .thickness = 0.0020, .snap_origin = false, .snap_insert = false, .bone_clearance_mm = 0.90 },
                    .{ .name = d_flex_dist[di], .p0 = off1(dg.p_mid, dg.p_dors, -(dg.r_p * 1.18 + 0.0012 * hw)), .pm = off1(dg.m_mid, dg.m_dors, -(dg.r_p * 1.00 + 0.0010 * hw)), .p1 = off1(dg.d_base, dg.d_dors, -dg.r_p * 0.90), .lat_dir = hr.h_rad, .outward_hint = safeNorm(dg.m_dors.mul(-0.65).add(dg.d_dors.mul(-0.35)), hr.h_palm), .w0 = fw_d * 1.05, .wm = fw_d * 0.95, .w1 = fw_d * 0.80, .thickness = 0.0017, .snap_origin = false, .snap_insert = true, .bone_clearance_mm = 0.80 },
                });
            }
        }
    }

    var arm_mid = try mb.captureLayerSurface();
    defer arm_mid.deinit();

    for (frames) |f| {
        const si = f.si;
        const h2 = anc.hum_shaft[si][2];
        const h3 = anc.hum_shaft[si][3];
        const h4 = anc.hum_shaft[si][4];
        const hr = f.hand;
        const hw = hr.hw;
        const hsl = hr.hsl;
        const st_ua_tri = ms.evalBioState(sp, bio_upper_arm, f.vol_triceps);

        const s_arm_mid = mb.scope(.{ .origin_part = f.arm_mask, .insert_part = f.arm_mask, .wrap_part = f.arm_mask, .part0 = f.arm_part }).withDrape(&arm_mid, 0.72);
        const s_hand_mid = mb.scope(.{ .origin_part = f.hand_mask, .insert_part = f.hand_mask, .wrap_part = f.hand_mask, .part0 = f.hand_part }).withDrape(&arm_mid, 0.72);

        const hs_half_w = (0.0160 + 0.0028 * st_ua_tri.width_scale) * k;
        const hs_apex_c = off1(lerpV(h2, h3, 0.08), f.ua_post, 0.015 * k);
        const hs_sh_c = off1(lerpV(h2, h3, 0.52), f.ua_post, 0.013 * k);
        const hs_mid_c = off1(lerpV(h3, h4, 0.60), f.ua_post, 0.014 * k);
        const olec = anc.olecranon[si];

        const bi_dist_med = off2(lerpV(f.elbow_mid, anc.radial_tub[si], 0.16), f.ua_ant, 0.0115 * k, f.ua_med, 0.0032 * k);
        const fa_p0 = lerpV(anc.hum_med_epi[si], anc.ulna_shaft[si][1], 0.25);
        const fa_p1 = lerpV(anc.hum_med_epi[si], anc.ulna_shaft[si][1], 0.44);
        const fa_p2 = lerpV(anc.hum_med_epi[si], anc.ulna_shaft[si][1], 0.62);

        try s_arm_mid.addApoList(&.{
            .{ .name = "triceps_horseshoe_aponeurosis", .origin_curve = crv(.{ off2(hs_sh_c, f.ua_lat, hs_half_w * 0.94, f.ua_down, 0.006 * k), off2(hs_apex_c, f.ua_lat, hs_half_w * 0.54, f.ua_down, 0.005 * k), off1(hs_apex_c, f.ua_post, 0.0015 * k), off2(hs_apex_c, f.ua_med, hs_half_w * 0.54, f.ua_down, 0.005 * k), off2(hs_sh_c, f.ua_med, hs_half_w * 0.94, f.ua_down, 0.006 * k) }), .insert_curve = crv(.{ off1(olec, f.ua_lat, 0.0112 * k), off1(olec, f.ua_lat, 0.0056 * k), olec, off1(olec, f.ua_med, 0.0056 * k), off1(olec, f.ua_med, 0.0112 * k) }), .mid_curve = crv(.{ off1(hs_mid_c, f.ua_lat, hs_half_w * 0.82), off2(hs_mid_c, f.ua_lat, hs_half_w * 0.42, f.ua_post, 0.0012 * k), off1(hs_mid_c, f.ua_post, 0.0016 * k), off2(hs_mid_c, f.ua_med, hs_half_w * 0.42, f.ua_post, 0.0012 * k), off1(hs_mid_c, f.ua_med, hs_half_w * 0.82) }), .outward_hint = f.ua_post, .snap_origin = false, .insert_outward_mm = 0.22, .bone_clearance_mm = 2.0, .thickness = 0.0022, .nu = 14, .nv = 18, .pin_drape_v0 = false, .pin_drape_v1 = true, .drape_shrinkwrap = true },
            .{ .name = "bicipital_aponeurosis", .origin_curve = crv(.{ off1(bi_dist_med, f.ua_up, 0.006 * k), bi_dist_med, off2(bi_dist_med, f.ua_down, 0.006 * k, f.ua_med, 0.0012 * k) }), .insert_curve = crv(.{ off2(fa_p0, f.ua_ant, 0.0105 * k, f.ua_med, 0.0035 * k), off2(fa_p1, f.ua_ant, 0.0100 * k, f.ua_med, 0.0040 * k), off2(fa_p2, f.ua_ant, 0.0090 * k, f.ua_med, 0.0040 * k) }), .mid_bias = f.ua_ant.mul(0.0020 * k).add(f.ua_med.mul(0.0014 * k)), .outward_hint = mixDir(f.ua_ant, 0.78, f.ua_med, 0.62), .snap_origin = false, .snap_insert = false, .bone_clearance_mm = 1.6, .thickness = 0.0014, .nu = 10, .nv = 14, .pin_drape_v0 = false, .pin_drape_v1 = false, .drape_shrinkwrap = true },
        });

        try s_hand_mid.addApoList(&.{
            .{ .name = "extensor_retinaculum", .origin_curve = crv(.{ off1(hr.rad_lat_rim_prox, hr.h_palm, 0.0026 * hw), off1(lerpV(hr.rad_lat_rim_prox, hr.rad_lat_rim_dist, 0.50), hr.h_palm, 0.0030 * hw), off1(hr.rad_lat_rim_dist, hr.h_palm, 0.0024 * hw) }), .insert_curve = crv(.{ off2(hr.ulna_sty_dors, hr.h_dist, -0.006 * hsl, hr.h_uln, 0.0020 * hw), off1(lerpV(hr.ulna_sty_dors, hr.triquetrum_dors, 0.52), hr.h_uln, 0.0024 * hw), off1(lerpV(hr.triquetrum_dors, anc.pisiform[si], 0.55), hr.h_dist, 0.0035 * hsl) }), .mid_curve = crv(.{ off2(lerpV(hr.lister_tub, hr.ulna_head_dors, 0.44), hr.h_dors, 0.0034 * hw, hr.h_dist, -0.004 * hsl), off1(lerpV(hr.comp3_epl, hr.comp4_edc_eip, 0.55), hr.h_dors, 0.0036 * hw), off2(hr.carpal_dors_arch, hr.h_dors, 0.0036 * hw, hr.h_dist, 0.002 * hsl) }), .outward_hint = hr.h_dors, .origin_part = f.arm_mask, .insert_part = f.wr_wrap_mask, .wrap_part = f.wr_wrap_mask, .part1 = f.arm_part, .origin_outward_mm = 0.20, .insert_outward_mm = 0.20, .bone_clearance_mm = 2.4, .thickness = 0.0027, .nu = 8, .nv = 24, .drape_clearance_mm = 1.05 },
            .{ .name = "flexor_retinaculum", .origin_curve = crv(.{ hr.scaphoid_tub, lerpV(hr.scaphoid_tub, hr.trapezium_ridge, 0.50), hr.trapezium_ridge }), .insert_curve = crv(.{ anc.pisiform[si], lerpV(anc.pisiform[si], hr.hook_of_hamate, 0.50), hr.hook_of_hamate }), .mid_curve = crv(.{ off2(hr.carpal_tunnel_c, hr.h_dist, -0.006 * hsl, hr.h_palm, 0.0038 * hw), off1(hr.carpal_tunnel_c, hr.h_palm, 0.0040 * hw), off2(hr.carpal_tunnel_c, hr.h_dist, 0.006 * hsl, hr.h_palm, 0.0038 * hw) }), .outward_hint = hr.h_palm, .wrap_part = f.wr_wrap_mask, .part1 = f.arm_part, .origin_outward_mm = 0.18, .insert_outward_mm = 0.18, .bone_clearance_mm = 2.2, .thickness = 0.0025, .nu = 8, .nv = 20, .drape_clearance_mm = 0.95 },
            .{ .name = "palmar_aponeurosis", .origin_curve = crv(.{ off3(hr.carpal_tunnel_c, hr.h_dist, 0.004 * hsl, hr.h_palm, 0.0042 * hw, hr.h_rad, 0.0086 * hw), off2(hr.carpal_tunnel_c, hr.h_dist, 0.004 * hsl, hr.h_palm, 0.0046 * hw), off3(hr.carpal_tunnel_c, hr.h_dist, 0.004 * hsl, hr.h_palm, 0.0042 * hw, hr.h_uln, 0.0086 * hw) }), .insert_curve = crv(.{ off1(lerpV(hr.digits[0].mc_mid, hr.digits[0].mc_head, 0.84), hr.h_palm, 0.0054 * hw), off1(lerpV(hr.digits[1].mc_mid, hr.digits[1].mc_head, 0.86), hr.h_palm, 0.0056 * hw), off1(lerpV(hr.digits[2].mc_mid, hr.digits[2].mc_head, 0.86), hr.h_palm, 0.0054 * hw), off1(lerpV(hr.digits[3].mc_mid, hr.digits[3].mc_head, 0.84), hr.h_palm, 0.0050 * hw) }), .mid_bias = hr.h_palm.mul(0.0022 * hw), .outward_hint = hr.h_palm, .snap_origin = false, .snap_insert = false, .bone_clearance_mm = 1.8, .thickness = 0.0018, .nu = 12, .nv = 12, .pin_drape_v0 = false, .pin_drape_v1 = false },
        });

        const j_names = [3][]const u8{ "junctura_tendinum_2_3", "junctura_tendinum_3_4", "junctura_tendinum_4_5" };
        const t_src = [3]f32{ 0.56, 0.58, 0.62 };
        const t_dst = [3]f32{ 0.74, 0.78, 0.76 };
        const s_hand_rib = mb.scope(.{ .origin_part = f.hand_mask, .insert_part = f.hand_mask, .wrap_part = f.hand_mask, .part0 = f.hand_part }).withOutward(0.20, 0.20).withDrape(&arm_mid, 0.35);
        for (0..3) |ji| {
            const da = hr.digits[ji];
            const db = hr.digits[ji + 1];
            const pa = off1(lerpV(da.mc_mid, da.mc_head, t_src[ji]), da.mc_dors, da.r_mc * 1.15 + 0.0016 * hw);
            const pb = off1(lerpV(db.mc_mid, db.mc_head, t_dst[ji]), db.mc_dors, db.r_mc * 1.15 + 0.0016 * hw);
            const span_dir = safeNorm(pb.sub(pa), hr.h_uln);
            try s_hand_rib.addRibbon(.{ .name = j_names[ji], .p0 = pa, .pm = off1(lerpV(pa, pb, 0.50), hr.h_dors, 0.0012 * hw), .p1 = pb, .lat_dir = safeNorm(span_dir.cross(hr.h_dors), hr.h_dist), .outward_hint = hr.h_dors, .w0 = 0.0013 * hw, .wm = 0.0014 * hw, .w1 = 0.0013 * hw, .thickness = 0.0011, .snap_origin = false, .snap_insert = false, .bone_clearance_mm = 0.85 });
        }
    }
}
