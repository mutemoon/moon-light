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
    // Skirt plates stay matte and dark: the chest and weapon keep the highlights (art.md 细节集中).
    const st_plate: mu.PartStyle = .{ .col = mu.mix3(pal.metal, pal.cloth_drk, 0.4), .metal = 0.15, .rough = 0.62, .ao = 0.88, .edge = 0.55, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
    try addBattleSkirts(out, prof.outfit, y_hip, hip_rx, hip_rz, st_pri, st_drk, st_sec, st_plate);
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
    st_armor: mu.PartStyle,
) !void {
    const pi = std.math.pi;
    // Angle 0 = front, +pi/2 = right. `fl` widens the hem outward, `t` thickens plates, `y` starts lower (second layer).
    const Tone = enum { pri, drk, trim, armor };
    const P = struct { a: f32, w: f32, l: f32, fl: f32 = 0.10, t: f32 = 0.014, y: f32 = 0, tone: Tone = .pri };
    const panels: []const P = switch (outfit) {
        // 重甲: hard plates over a cloth layer, open in front, long behind.
        .heavy_warden => &.{
            .{ .a = 0.0, .w = 0.09, .l = 0.50, .fl = 0.06, .tone = .drk },
            .{ .a = pi, .w = 0.20, .l = 0.54, .fl = 0.10, .tone = .drk },
            .{ .a = -0.55, .w = 0.12, .l = 0.34, .fl = 0.14, .t = 0.030, .tone = .armor },
            .{ .a = 0.62, .w = 0.11, .l = 0.30, .fl = 0.14, .t = 0.030, .tone = .armor },
            .{ .a = -1.55, .w = 0.15, .l = 0.40, .fl = 0.18, .t = 0.030, .tone = .armor },
            .{ .a = 1.50, .w = 0.13, .l = 0.36, .fl = 0.16, .t = 0.030, .tone = .armor },
        },
        .heavy_grit => &.{
            .{ .a = pi, .w = 0.22, .l = 0.40, .fl = 0.12, .tone = .drk },
            .{ .a = -0.40, .w = 0.14, .l = 0.26, .fl = 0.20, .t = 0.034, .tone = .armor },
            .{ .a = 0.48, .w = 0.12, .l = 0.22, .fl = 0.20, .t = 0.034, .tone = .armor },
            .{ .a = -1.60, .w = 0.17, .l = 0.30, .fl = 0.24, .t = 0.034, .tone = .armor },
            .{ .a = 1.55, .w = 0.15, .l = 0.27, .fl = 0.22, .t = 0.034, .tone = .armor },
            .{ .a = -1.60, .w = 0.13, .l = 0.20, .fl = 0.28, .t = 0.024, .y = 0.10, .tone = .trim },
        },
        // 玄: knee-length lamellar bell, the heaviest hem on the field.
        .overlord_soot => &.{
            .{ .a = 0.0, .w = 0.14, .l = 0.66, .fl = 0.20, .tone = .drk },
            .{ .a = pi, .w = 0.24, .l = 0.72, .fl = 0.24, .tone = .drk },
            .{ .a = -1.45, .w = 0.18, .l = 0.64, .fl = 0.28, .t = 0.028, .tone = .armor },
            .{ .a = 1.50, .w = 0.17, .l = 0.60, .fl = 0.26, .t = 0.028, .tone = .armor },
            .{ .a = -0.70, .w = 0.13, .l = 0.40, .fl = 0.22, .t = 0.032, .y = 0.06, .tone = .armor },
            .{ .a = 2.30, .w = 0.14, .l = 0.44, .fl = 0.22, .t = 0.032, .y = 0.06, .tone = .armor },
        },
        // 短打: short flaps, legs read clearly.
        .agile_ash => &.{
            .{ .a = 0.25, .w = 0.10, .l = 0.20, .fl = 0.06 },
            .{ .a = pi, .w = 0.14, .l = 0.26, .fl = 0.06, .tone = .drk },
            .{ .a = 2.70, .w = 0.05, .l = 0.48, .fl = 0.10, .t = 0.010 },
        },
        .agile_shard => &.{
            .{ .a = -1.50, .w = 0.12, .l = 0.52, .fl = 0.12 },
            .{ .a = 0.20, .w = 0.09, .l = 0.16, .fl = 0.05, .tone = .trim },
            .{ .a = pi, .w = 0.12, .l = 0.18, .fl = 0.05, .tone = .drk },
        },
        .wire_cord => &.{
            .{ .a = pi - 0.30, .w = 0.05, .l = 0.58, .fl = 0.08, .t = 0.010, .tone = .drk },
            .{ .a = pi + 0.30, .w = 0.05, .l = 0.50, .fl = 0.08, .t = 0.010, .tone = .drk },
        },
        .brawler_coat => &.{
            .{ .a = 0.0, .w = 0.16, .l = 0.18, .fl = 0.08, .t = 0.022, .tone = .trim },
            .{ .a = pi, .w = 0.18, .l = 0.22, .fl = 0.08, .tone = .drk },
            .{ .a = -1.55, .w = 0.13, .l = 0.20, .fl = 0.10 },
            .{ .a = 1.55, .w = 0.13, .l = 0.17, .fl = 0.10 },
        },
        // 长袍: long hems, each with its own outline.
        .warlord_pyre => &.{
            .{ .a = -0.32, .w = 0.10, .l = 0.86, .fl = 0.14 },
            .{ .a = 0.36, .w = 0.09, .l = 0.80, .fl = 0.14 },
            .{ .a = pi, .w = 0.22, .l = 0.94, .fl = 0.20, .tone = .drk },
            .{ .a = -1.55, .w = 0.15, .l = 0.88, .fl = 0.20 },
            .{ .a = 1.55, .w = 0.14, .l = 0.84, .fl = 0.18 },
            .{ .a = 0.0, .w = 0.06, .l = 0.30, .fl = 0.04, .t = 0.018, .tone = .trim },
        },
        .duelist_glint => &.{
            .{ .a = pi - 0.24, .w = 0.07, .l = 0.86, .fl = 0.05, .tone = .drk },
            .{ .a = pi + 0.24, .w = 0.07, .l = 0.86, .fl = 0.05, .tone = .drk },
            .{ .a = -1.55, .w = 0.10, .l = 0.14, .fl = 0.04 },
            .{ .a = 1.55, .w = 0.10, .l = 0.14, .fl = 0.04 },
        },
        .dancer_plume => &.{
            .{ .a = 0.0, .w = 0.12, .l = 0.40, .fl = 0.32, .tone = .trim },
            .{ .a = 1.05, .w = 0.13, .l = 0.46, .fl = 0.34 },
            .{ .a = 2.10, .w = 0.13, .l = 0.50, .fl = 0.36, .tone = .drk },
            .{ .a = pi, .w = 0.14, .l = 0.54, .fl = 0.36 },
            .{ .a = -2.10, .w = 0.13, .l = 0.48, .fl = 0.36, .tone = .drk },
            .{ .a = -1.05, .w = 0.13, .l = 0.44, .fl = 0.34 },
        },
        // 兽皮: ragged strips of uneven length.
        .beast_storm => &.{
            .{ .a = 0.15, .w = 0.05, .l = 0.30, .fl = 0.10, .tone = .drk },
            .{ .a = -0.60, .w = 0.06, .l = 0.46, .fl = 0.14 },
            .{ .a = 0.85, .w = 0.05, .l = 0.24, .fl = 0.12, .tone = .drk },
            .{ .a = -1.50, .w = 0.07, .l = 0.52, .fl = 0.16 },
            .{ .a = 1.70, .w = 0.06, .l = 0.38, .fl = 0.14 },
            .{ .a = 2.60, .w = 0.08, .l = 0.56, .fl = 0.12, .tone = .drk },
            .{ .a = -2.50, .w = 0.06, .l = 0.34, .fl = 0.12 },
        },
    };
    for (panels) |pn| {
        const st = switch (pn.tone) {
            .pri => st_pri,
            .drk => st_drk,
            .trim => st_trim,
            .armor => st_armor,
        };
        // Nearest of the four skirt bones.
        const a = std.math.atan2(@sin(pn.a), @cos(pn.a));
        const b: GameBone = if (@abs(a) <= pi * 0.25) .skirt_f else if (@abs(a) >= pi * 0.75) .skirt_b else if (a > 0) .skirt_r else .skirt_l;
        const dir = Vec3.init(@cos(pn.a), 0, @sin(pn.a));
        const right = Vec3.init(-dir.z, 0, dir.x);
        const r_out = @sqrt((dir.x * hip_rx) * (dir.x * hip_rx) + (dir.z * hip_rz) * (dir.z * hip_rz)) + 0.018 + pn.t * 0.5;
        const top = y_hip + 0.04 - pn.y;
        const p0 = dir.mul(r_out).add(Vec3.init(0, top, 0));
        const p1 = dir.mul(r_out + pn.fl * 0.45).add(Vec3.init(0, top - pn.l * 0.45, 0));
        const p2 = dir.mul(r_out + pn.fl).add(Vec3.init(0, top - pn.l, 0));
        const nodes = [_]mu.RibbonNode{
            .{ .p = p0, .right = right, .half_w = pn.w * 0.72, .thick = pn.t + 0.002, .st = st, .b0 = b },
            .{ .p = p1, .right = right, .half_w = pn.w * 0.92, .thick = pn.t, .st = st, .b0 = b },
            .{ .p = p2, .right = right, .half_w = pn.w, .thick = pn.t * 0.7, .st = st, .b0 = b },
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
        // 重甲: broad capes.
        .heavy_warden => .{ .w0 = 0.16, .w1 = 0.24, .len = 0.86, .z_off = -0.08 },
        .heavy_grit => .{ .w0 = 0.17, .w1 = 0.26, .len = 0.78, .z_off = -0.10 },
        .overlord_soot => .{ .w0 = 0.18, .w1 = 0.28, .len = 0.98, .z_off = -0.06 },
        // 短打: long narrow sashes off one shoulder; 魁 a short shoulder mantle.
        .agile_ash => .{ .w0 = 0.05, .w1 = 0.07, .len = 1.05, .z_off = 0.12 },
        .agile_shard => .{ .w0 = 0.05, .w1 = 0.065, .len = 0.95, .z_off = -0.12 },
        .wire_cord => .{ .w0 = 0.045, .w1 = 0.06, .len = 1.12, .z_off = 0.10 },
        .brawler_coat => .{ .w0 = 0.20, .w1 = 0.25, .len = 0.34, .z_off = -0.10 },
        // 长袍: 炽 a long cape, 甄 a capelet, 翎 a silk streamer.
        .warlord_pyre => .{ .w0 = 0.15, .w1 = 0.22, .len = 1.05, .z_off = -0.09 },
        .duelist_glint => .{ .w0 = 0.12, .w1 = 0.15, .len = 0.40, .z_off = 0.08 },
        .dancer_plume => .{ .w0 = 0.06, .w1 = 0.09, .len = 1.15, .z_off = 0.00 },
        // 兽皮: short fur mantle.
        .beast_storm => .{ .w0 = 0.15, .w1 = 0.24, .len = 0.56, .z_off = -0.09 },
    };

    const steps = 5;
    var nodes: [steps]mu.RibbonNode = undefined;
    for (0..steps) |i| {
        const f = @as(f32, @floatFromInt(i)) / @as(f32, steps - 1);
        const drop = f * cfg.len;
        const back = -chest_rx - 0.04 - 0.16 * @min(1, cfg.len / 0.8) * f - 0.03 * @sin(f * std.math.pi); // short mantles hang, long capes sweep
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
