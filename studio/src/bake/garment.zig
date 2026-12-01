//! Independent Guofeng anime garments, asymmetric pauldrons, team capes, battle skirts & orbiting shields.
//! Emits manifold Game-space geometry expanded safely outside the baked body mesh to avoid any clipping.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const garment_extra = @import("garment_extra.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;
const GameBone = hs.GameBone;

pub fn buildGarments(out: *BakeMesh, prof: hs.HeroProfile, sp: spec.CharSpec, hr: hs.HangRig, lod_level: u8) !void {
    const pal = prof.pal;
    const s = hr.scale;
    const segs: usize = if (lod_level == 0) 18 else 12;
    const limb_segs: usize = if (lod_level == 0) 12 else 8;

    const st_pri: mu.PartStyle = .{ .col = pal.cloth_pri, .rough = 0.64, .ao = 0.90, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
    const st_sec: mu.PartStyle = .{ .col = pal.cloth_sec, .rough = 0.68, .ao = 0.92, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
    const st_drk: mu.PartStyle = .{ .col = pal.cloth_drk, .rough = 0.72, .ao = 0.88, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
    const st_armor: mu.PartStyle = .{ .col = pal.metal, .metal = 0.74, .rough = 0.36, .ao = 0.90, .edge = 0.64, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_metal };
    const st_metal: mu.PartStyle = .{ .col = pal.metal, .metal = 0.78, .rough = 0.34, .ao = 0.90, .edge = 0.64, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
    const st_trim: mu.PartStyle = .{ .col = pal.trim, .metal = 0.88, .rough = 0.26, .ao = 0.96, .edge = 0.72, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
    const st_accent: mu.PartStyle = .{ .col = pal.accent, .emissive = 0.24, .rough = 0.35, .ao = 0.96, .mat_id = hs.MatId.anime_glow, .fam_id = hs.Fam.glow };
    const st_team: mu.PartStyle = .{ .col = pal.cloth_pri, .rough = 0.58, .ao = 0.94, .mat_id = hs.MatId.anime_cloth_team, .fam_id = hs.Fam.anime_cloth, .team_frac = 0.92 };

    // Key anatomical ring heights in Game space
    const y_hip = sp.y_hip_wide * s;
    const y_iliac = sp.y_iliac * s;
    const y_waist = sp.y_waist * s;
    const y_under = sp.y_underbust * s;
    const y_bust = sp.y_bust * s;
    const y_clav = sp.y_clavicle * s;
    const y_neck = sp.y_neck_base * s;

    const chest_rx = sp.chest_rz * s + 0.042;
    const chest_rz = sp.chest_rx * s + 0.036;
    const waist_rx = sp.waist_rz * s + 0.028;
    const waist_rz = sp.waist_rx * s + 0.028;
    const hip_rx = @max(sp.hip_rz_front, sp.hip_rz_back) * s + 0.030;
    const hip_rz = sp.hip_rx * s + 0.030;

    // 1. Cross-collar Guofeng tunic + inner collar + wide sash belt
    const tunic_rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(0.0, y_hip, 0), .rx = hip_rx, .rz = hip_rz, .st = st_pri, .b0 = .hips, .w0 = 0.8, .b1 = .spine },
        .{ .center = Vec3.init(0.005, y_iliac, 0), .rx = waist_rx * 1.05, .rz = waist_rz * 1.05, .st = st_pri, .b0 = .spine, .w0 = 0.7, .b1 = .hips },
        .{ .center = Vec3.init(0.010, y_waist, 0), .rx = waist_rx, .rz = waist_rz, .st = st_pri, .b0 = .spine, .w0 = 0.65, .b1 = .chest },
        .{ .center = Vec3.init(0.005, y_under, 0), .rx = chest_rx * 0.96, .rz = chest_rz * 0.96, .st = st_pri, .b0 = .chest, .w0 = 0.85, .b1 = .spine },
        .{ .center = Vec3.init(0.0, y_bust, 0), .rx = chest_rx, .rz = chest_rz, .st = st_pri, .b0 = .chest },
        .{ .center = Vec3.init(-0.008, y_clav, 0), .rx = chest_rx * 0.86, .rz = chest_rz * 0.88, .st = st_pri, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
    };
    try mu.addLoftedTube(out, &tunic_rings, segs, false, false);

    // Stand inner cross-collar (素白里衣立领)
    const collar_rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(0.002, y_clav - 0.01, 0), .rx = sp.neck_rz * s + 0.024, .rz = sp.neck_rx * s + 0.024, .st = st_sec, .b0 = .chest, .w0 = 0.7, .b1 = .neck },
        .{ .center = Vec3.init(-0.004, y_neck + 0.018, 0), .rx = sp.neck_rz * s + 0.018, .rz = sp.neck_rx * s + 0.018, .st = st_sec, .b0 = .neck, .w0 = 0.8, .b1 = .chest },
    };
    try mu.addLoftedTube(out, &collar_rings, segs, false, false);

    // Wide martial sash / belt (腰封 + 金属带扣)
    const belt_rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(0.006, y_iliac - 0.01, 0), .rx = waist_rx * 1.12, .rz = waist_rz * 1.12, .st = st_drk, .b0 = .spine, .w0 = 0.6, .b1 = .hips },
        .{ .center = Vec3.init(0.010, y_waist + 0.01, 0), .rx = waist_rx * 1.09, .rz = waist_rz * 1.09, .st = st_drk, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
        .{ .center = Vec3.init(0.010, y_waist + 0.032, 0), .rx = waist_rx * 1.10, .rz = waist_rz * 1.10, .st = st_trim, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
    };
    try mu.addLoftedTube(out, &belt_rings, segs, false, false);
    try mu.addBox(out, Vec3.init(waist_rx * 1.12, y_waist + 0.005, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.018, 0.038, 0.042 }, st_trim, .spine);

    // 2. Sleeves & Bracers (left & right arms)
    const sh_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.upper_arm_l)]);
    const el_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.forearm_l)]);
    const wr_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.hand_l)]);
    const sh_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.upper_arm_r)]);
    const el_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.forearm_r)]);
    const wr_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.hand_r)]);

    try addSleeveAndBracer(out, sh_l, el_l, wr_l, .arm_l, .fore_l, prof.outfit, st_pri, st_sec, st_armor, st_trim, limb_segs);
    try addSleeveAndBracer(out, sh_r, el_r, wr_r, .arm_r, .fore_r, prof.outfit, st_pri, st_sec, st_armor, st_trim, limb_segs);

    // 3. Trousers & Martial Boots (left & right legs)
    const hp_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.thigh_l)]);
    const kn_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.shin_l)]);
    const ak_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.foot_l)]);
    const hp_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.thigh_r)]);
    const kn_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.shin_r)]);
    const ak_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.foot_r)]);

    try addTrouserAndBoot(out, hp_l, kn_l, ak_l, .thigh_l, .shin_l, .foot_l, sp, s, st_drk, st_armor, st_trim, limb_segs);
    try addTrouserAndBoot(out, hp_r, kn_r, ak_r, .thigh_r, .shin_r, .foot_r, sp, s, st_drk, st_armor, st_trim, limb_segs);

    // 4. Dynamic Skirts (skirt_f/b/l/r) & Team Cape / Sash (cape0..4)
    try addBattleSkirts(out, prof.outfit, y_hip, hip_rx, hip_rz, st_pri, st_drk, st_sec);
    try addTeamCape(out, prof.outfit, y_clav, chest_rx, chest_rz, st_team, st_trim);

    // 5. Outfit-specific hero armor / signature attachments
    switch (prof.outfit) {
        .heavy_warden => {
            // Tapered armored chestplate + asymmetric large left pauldron (shell_l) + small right strap + 6 orbiting shields (shell0..5)
            try mu.addOctPrism(out, Vec3.init(chest_rx * 0.72, y_under, 0), Vec3.init(chest_rx * 0.80, y_clav - 0.02, 0), .{ chest_rx * 0.24, chest_rz * 0.78 }, .{ chest_rx * 0.18, chest_rz * 0.64 }, 6, st_armor, .chest);
            try mu.addBox(out, Vec3.init(chest_rx * 0.98, y_bust + 0.01, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.016, 0.036, 0.036 }, st_accent, .chest);

            // Asymmetric layered left pauldron (`shell_l`)
            const p_shl = Vec3.init(sh_l.x, sh_l.y + 0.03, sh_l.z - 0.04);
            try mu.addOctPrism(out, p_shl.add(Vec3.init(0, -0.02, 0.02)), p_shl.add(Vec3.init(0, 0.055, -0.04)), .{ 0.125, 0.135 }, .{ 0.085, 0.095 }, 6, st_armor, .shell_l);
            try mu.addOctPrism(out, p_shl.add(Vec3.init(0, 0.05, -0.035)), p_shl.add(Vec3.init(0, 0.072, -0.048)), .{ 0.092, 0.102 }, .{ 0.068, 0.078 }, 6, st_trim, .shell_l);
            // Minimal right shoulder strap (`shell_r`) for clear asymmetry
            try mu.addBox(out, Vec3.init(sh_r.x, sh_r.y + 0.025, sh_r.z + 0.015), Vec3.init(1, 0, 0), Vec3.init(0, 0.96, 0.28), .{ 0.072, 0.022, 0.068 }, st_armor, .shell_r);

            // 6 sleek beveled shields orbiting lower waist/flanks/back (`shell0..5`), open across front chest & face
            const shell_angles = [6]f32{ 1.15, 2.02, 2.85, 3.68, 4.48, -1.15 };
            const shell_sizes = [6][2]f32{ .{ 0.11, 0.18 }, .{ 0.09, 0.14 }, .{ 0.12, 0.20 }, .{ 0.09, 0.15 }, .{ 0.11, 0.17 }, .{ 0.08, 0.13 } };
            for (shell_angles, shell_sizes, 0..) |ang, sz, si| {
                const rr: f32 = 0.40;
                const sc = Vec3.init(@cos(ang) * rr, y_waist + 0.02 + @sin(@as(f32, @floatFromInt(si)) * 1.9) * 0.05, @sin(ang) * rr);
                const out_n = Vec3.init(@cos(ang), 0, @sin(ang));
                const sb: GameBone = @enumFromInt(@intFromEnum(GameBone.shell0) + si);
                try mu.addOctPrism(out, sc.add(Vec3.init(0, -sz[1] * 0.8, 0)), sc.add(Vec3.init(0, sz[1] * 0.8, 0)), .{ 0.018, sz[0] * 0.72 }, .{ 0.018, sz[0] * 0.88 }, 6, st_metal, sb);
                try mu.addBox(out, sc.add(out_n.mul(0.015)), out_n, Vec3.init(0, 1, 0), .{ 0.008, sz[1] * 0.48, 0.018 }, st_trim, sb);
                if (si == 2) try mu.addBox(out, sc.add(out_n.mul(0.019)), out_n, Vec3.init(0, 1, 0), .{ 0.008, 0.036, 0.032 }, st_accent, sb);
            }
        },
        .agile_ash => {
            // Sleek chest wrap + asymmetric single left shoulder guard + spirit bamboo stalk slung across back
            try mu.addOctPrism(out, Vec3.init(sh_l.x, sh_l.y, sh_l.z), Vec3.init(sh_l.x, sh_l.y + 0.042, sh_l.z - 0.035), .{ 0.088, 0.085 }, .{ 0.058, 0.055 }, 6, st_armor, .shell_l);
            // Slanted bamboo stalk across back (bound to chest)
            const b0 = Vec3.init(-chest_rx * 1.15, y_waist + 0.04, -0.18);
            const b1 = Vec3.init(-chest_rx * 1.18, y_clav + 0.28, 0.20);
            const bam_st: mu.PartStyle = .{ .col = .{ 0.16, 0.24, 0.18 }, .rough = 0.65, .ao = 0.9, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
            try mu.addOctPrism(out, b0, b1, .{ 0.022, 0.022 }, .{ 0.018, 0.018 }, 6, bam_st, .chest);
            try mu.addBox(out, b1, Vec3.init(-1, 0, 0), Vec3.init(0, 1, 0), .{ 0.010, 0.045, 0.022 }, st_accent, .chest);
        },
        .warlord_pyre => {
            // Fitted tapered breastplate + small crimson core + strongly asymmetric shoulders (horned left pauldron vs minimal right guard)
            try mu.addOctPrism(out, Vec3.init(chest_rx * 0.74, y_under, 0), Vec3.init(chest_rx * 0.82, y_clav - 0.02, 0), .{ chest_rx * 0.22, chest_rz * 0.72 }, .{ chest_rx * 0.17, chest_rz * 0.58 }, 6, st_armor, .chest);
            try mu.addBox(out, Vec3.init(chest_rx * 0.99, y_bust + 0.01, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.016, 0.042, 0.028 }, st_accent, .chest);

            // Dominant left horned warlord pauldron (`shell_l`)
            const sc_l = Vec3.init(sh_l.x, sh_l.y + 0.032, sh_l.z - 0.035);
            try mu.addOctPrism(out, sc_l.add(Vec3.init(0, -0.02, 0.02)), sc_l.add(Vec3.init(0, 0.055, -0.04)), .{ 0.125, 0.135 }, .{ 0.082, 0.092 }, 6, st_armor, .shell_l);
            try mu.addOctPrism(out, sc_l.add(Vec3.init(0, 0.04, -0.06)), sc_l.add(Vec3.init(-0.04, 0.21, -0.17)), .{ 0.028, 0.016 }, .{ 0.005, 0.005 }, 4, st_trim, .shell_l);
            // Compact right guard (`shell_r`) for clear asymmetry
            const sc_r = Vec3.init(sh_r.x, sh_r.y + 0.025, sh_r.z + 0.02);
            try mu.addOctPrism(out, sc_r.add(Vec3.init(0, -0.01, -0.01)), sc_r.add(Vec3.init(0, 0.032, 0.02)), .{ 0.072, 0.072 }, .{ 0.050, 0.050 }, 6, st_armor, .shell_r);
        },
        else => try garment_extra.buildExtraOutfit(out, prof.outfit, .{
            .chest_rx = chest_rx,
            .chest_rz = chest_rz,
            .waist_rx = waist_rx,
            .waist_rz = waist_rz,
            .y_waist = y_waist,
            .y_under = y_under,
            .y_bust = y_bust,
            .y_clav = y_clav,
            .sh_l = sh_l,
            .sh_r = sh_r,
            .kn_l = kn_l,
            .ak_l = ak_l,
            .kn_r = kn_r,
            .ak_r = ak_r,
            .st_pri = st_pri,
            .st_sec = st_sec,
            .st_drk = st_drk,
            .st_armor = st_armor,
            .st_metal = st_metal,
            .st_trim = st_trim,
            .st_accent = st_accent,
            .st_team = st_team,
        }),
    }
}

fn addSleeveAndBracer(
    out: *BakeMesh,
    sh: Vec3,
    el: Vec3,
    wr: Vec3,
    b_arm: GameBone,
    b_fore: GameBone,
    outfit: hs.OutfitStyle,
    st_pri: mu.PartStyle,
    st_sec: mu.PartStyle,
    st_metal: mu.PartStyle,
    st_trim: mu.PartStyle,
    segs: usize,
) !void {
    const r_sh: f32 = switch (outfit) {
        .heavy_warden, .heavy_grit, .overlord_soot, .beast_storm, .brawler_coat => 0.096,
        .agile_ash, .agile_shard, .duelist_glint, .dancer_plume, .wire_cord => 0.075,
        .warlord_pyre => 0.090,
    };
    const r_el: f32 = switch (outfit) {
        .heavy_warden, .heavy_grit, .overlord_soot, .beast_storm, .brawler_coat => 0.078,
        .agile_ash, .agile_shard, .duelist_glint, .dancer_plume, .wire_cord => 0.063,
        .warlord_pyre => 0.080,
    };
    const r_wr: f32 = 0.054;

    const sleeve_rings = [_]mu.RingSpec{
        .{ .center = sh.add(Vec3.init(0, 0.02, 0)), .rx = r_sh, .rz = r_sh, .st = st_pri, .b0 = b_arm },
        .{ .center = el.add(Vec3.init(0, 0.03, 0)), .rx = r_el, .rz = r_el, .st = st_pri, .b0 = b_arm, .w0 = 0.5, .b1 = b_fore },
        .{ .center = el.add(wr.sub(el).mul(0.25)), .rx = r_el * 0.86, .rz = r_el * 0.86, .st = st_sec, .b0 = b_fore },
    };
    try mu.addLoftedTube(out, &sleeve_rings, segs, false, false);

    // Forearm armored bracer
    const bracer_rings = [_]mu.RingSpec{
        .{ .center = el.add(wr.sub(el).mul(0.25)), .rx = r_el * 0.88, .rz = r_el * 0.88, .st = st_metal, .b0 = b_fore },
        .{ .center = wr.add(Vec3.init(0, 0.02, 0)), .rx = r_wr, .rz = r_wr, .st = st_metal, .b0 = b_fore, .w0 = 0.85, .b1 = b_arm },
        .{ .center = wr.add(Vec3.init(0, 0.005, 0)), .rx = r_wr * 1.06, .rz = r_wr * 1.06, .st = st_trim, .b0 = b_fore },
    };
    try mu.addLoftedTube(out, &bracer_rings, segs, false, false);
}

fn addTrouserAndBoot(
    out: *BakeMesh,
    hp: Vec3,
    kn: Vec3,
    ak: Vec3,
    b_thigh: GameBone,
    b_shin: GameBone,
    b_foot: GameBone,
    sp: spec.CharSpec,
    s: f32,
    st_drk: mu.PartStyle,
    st_metal: mu.PartStyle,
    st_trim: mu.PartStyle,
    segs: usize,
) !void {
    const r_th = @max(sp.thigh_rx, sp.thigh_rz) * s + 0.024;
    const r_kn = sp.knee_r * s + 0.020;
    const r_ca = @max(sp.calf_rx, sp.calf_rz) * s + 0.021;
    const r_ak = @max(sp.ankle_rx, sp.ankle_rz) * s + 0.018;

    const leg_rings = [_]mu.RingSpec{
        .{ .center = ak, .rx = r_ak * 1.08, .rz = r_ak * 1.08, .st = st_metal, .b0 = b_shin, .w0 = 0.85, .b1 = b_foot },
        .{ .center = ak.add(kn.sub(ak).mul(0.45)), .rx = r_ca * 1.05, .rz = r_ca * 1.05, .st = st_metal, .b0 = b_shin },
        .{ .center = ak.add(kn.sub(ak).mul(0.55)), .rx = r_ca * 1.12, .rz = r_ca * 1.12, .st = st_trim, .b0 = b_shin },
        .{ .center = kn, .rx = r_kn, .rz = r_kn, .st = st_drk, .b0 = b_shin, .w0 = 0.5, .b1 = b_thigh },
        .{ .center = hp.add(Vec3.init(0, -0.02, 0)), .rx = r_th, .rz = r_th, .st = st_drk, .b0 = b_thigh },
    };
    try mu.addLoftedTube(out, &leg_rings, segs, false, false);

    // Martial boot foot box (upturned toe cap)
    const foot_c = Vec3.init(ak.x + 0.055, ak.y * 0.45, ak.z);
    try mu.addBox(out, foot_c, Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ sp.foot_len * s * 0.55, ak.y * 0.48, r_ak * 1.18 }, st_drk, b_foot);
}

fn addBattleSkirts(
    out: *BakeMesh,
    outfit: hs.OutfitStyle,
    y_hip: f32,
    hip_rx: f32,
    hip_rz: f32,
    st_pri: mu.PartStyle,
    st_drk: mu.PartStyle,
    st_trim: mu.PartStyle,
) !void {
    const len: f32 = switch (outfit) {
        .heavy_warden, .heavy_grit, .brawler_coat => 0.42,
        .agile_ash, .agile_shard, .wire_cord => 0.34,
        .warlord_pyre, .duelist_glint, .dancer_plume, .overlord_soot, .beast_storm => 0.52,
    };
    const panels = [_]struct { b: GameBone, ang: f32, w: f32, l: f32, st: mu.PartStyle }{
        .{ .b = .skirt_f, .ang = 0.0, .w = 0.11, .l = len * 0.92, .st = st_trim },
        .{ .b = .skirt_b, .ang = std.math.pi, .w = 0.16, .l = len * 1.05, .st = st_drk },
        .{ .b = .skirt_l, .ang = -std.math.pi * 0.5, .w = 0.14, .l = len, .st = st_pri },
        .{ .b = .skirt_r, .ang = std.math.pi * 0.5, .w = 0.13, .l = len * 0.96, .st = st_pri },
    };
    for (panels) |pn| {
        const dir = Vec3.init(@cos(pn.ang), 0, @sin(pn.ang));
        const right = Vec3.init(-dir.z, 0, dir.x);
        const r_out = @sqrt((dir.x * hip_rx) * (dir.x * hip_rx) + (dir.z * hip_rz) * (dir.z * hip_rz)) + 0.018;
        const p0 = dir.mul(r_out).add(Vec3.init(0, y_hip + 0.04, 0));
        const p1 = dir.mul(r_out + 0.05).add(Vec3.init(0, y_hip - pn.l * 0.45, 0));
        const p2 = dir.mul(r_out + 0.10).add(Vec3.init(0, y_hip - pn.l, 0));
        const nodes = [_]mu.RibbonNode{
            .{ .p = p0, .right = right, .half_w = pn.w * 0.72, .thick = 0.016, .st = pn.st, .b0 = pn.b },
            .{ .p = p1, .right = right, .half_w = pn.w * 0.92, .thick = 0.014, .st = pn.st, .b0 = pn.b },
            .{ .p = p2, .right = right, .half_w = pn.w, .thick = 0.010, .st = pn.st, .b0 = pn.b },
        };
        try mu.addThickRibbon(out, &nodes);
    }
}

fn addTeamCape(
    out: *BakeMesh,
    outfit: hs.OutfitStyle,
    y_clav: f32,
    chest_rx: f32,
    chest_rz: f32,
    st_team: mu.PartStyle,
    st_trim: mu.PartStyle,
) !void {
    const CapeCfg = struct { w0: f32, w1: f32, len: f32, z_off: f32 };
    const cfg: CapeCfg = switch (outfit) {
        .heavy_warden => .{ .w0 = 0.14, .w1 = 0.20, .len = 0.82, .z_off = -0.10 },
        .agile_ash => .{ .w0 = 0.08, .w1 = 0.13, .len = 0.94, .z_off = 0.11 },
        .warlord_pyre => .{ .w0 = 0.13, .w1 = 0.18, .len = 0.84, .z_off = -0.09 },
        .agile_shard => .{ .w0 = 0.10, .w1 = 0.15, .len = 0.86, .z_off = -0.10 },
        .duelist_glint => .{ .w0 = 0.10, .w1 = 0.16, .len = 0.94, .z_off = 0.08 },
        .dancer_plume => .{ .w0 = 0.12, .w1 = 0.20, .len = 0.96, .z_off = 0.00 },
        .wire_cord => .{ .w0 = 0.09, .w1 = 0.15, .len = 0.90, .z_off = 0.10 },
        .heavy_grit => .{ .w0 = 0.15, .w1 = 0.22, .len = 0.86, .z_off = -0.10 },
        .overlord_soot => .{ .w0 = 0.14, .w1 = 0.21, .len = 0.90, .z_off = -0.08 },
        .beast_storm => .{ .w0 = 0.14, .w1 = 0.21, .len = 0.84, .z_off = -0.09 },
        .brawler_coat => .{ .w0 = 0.14, .w1 = 0.20, .len = 0.82, .z_off = -0.11 },
    };

    const steps = 5;
    var nodes: [steps]mu.RibbonNode = undefined;
    for (0..steps) |i| {
        const f = @as(f32, @floatFromInt(i)) / @as(f32, steps - 1);
        const drop = f * cfg.len;
        const back = -chest_rx - 0.04 - 0.16 * f - 0.03 * @sin(f * std.math.pi);
        const w = cfg.w0 + (cfg.w1 - cfg.w0) * f;
        const b: GameBone = @enumFromInt(@intFromEnum(GameBone.cape0) + i);
        const b_prev: GameBone = if (i == 0) .chest else @enumFromInt(@intFromEnum(GameBone.cape0) + i - 1);
        nodes[i] = .{
            .p = Vec3.init(back, y_clav + 0.02 - drop, cfg.z_off),
            .right = Vec3.init(0, 0, 1),
            .half_w = w,
            .thick = 0.015,
            .st = if (i == steps - 1 and outfit != .agile_ash) st_trim else st_team,
            .b0 = b,
            .w0 = if (i == 0) 0.7 else 0.78,
            .b1 = b_prev,
        };
    }
    try mu.addThickRibbon(out, &nodes);
    _ = chest_rz;
}
