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

    const tunic_rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(0.0, y_hip, 0), .rx = hip_rx, .rz = hip_rz, .st = st_pri, .b0 = .hips, .w0 = 0.8, .b1 = .spine },
        .{ .center = Vec3.init(0.005, y_iliac, 0), .rx = waist_rx * 1.05, .rz = waist_rz * 1.05, .st = st_pri, .b0 = .spine, .w0 = 0.7, .b1 = .hips },
        .{ .center = Vec3.init(0.010, y_waist, 0), .rx = waist_rx, .rz = waist_rz, .st = st_pri, .b0 = .spine, .w0 = 0.65, .b1 = .chest },
        .{ .center = Vec3.init(0.005, y_under, 0), .rx = chest_rx * 0.96, .rz = chest_rz * 0.96, .st = st_pri, .b0 = .chest, .w0 = 0.85, .b1 = .spine },
        .{ .center = Vec3.init(0.0, y_bust, 0), .rx = chest_rx, .rz = chest_rz, .st = st_pri, .b0 = .chest },
        .{ .center = Vec3.init(-0.008, y_clav, 0), .rx = chest_rx * 0.86, .rz = chest_rz * 0.88, .st = st_pri, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
    };
    try mu.addLoftedTube(out, &tunic_rings, segs, false, false);

    const is_gundam = prof.outfit == .heavy_warden or prof.outfit == .agile_ash;
    const collar_st = if (is_gundam) st_pri else st_sec;
    const collar_rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(0.002, y_clav - 0.014, 0), .rx = sp.neck_rz * s + (if (is_gundam) @as(f32, 0.040) else 0.024), .rz = sp.neck_rx * s + (if (is_gundam) @as(f32, 0.046) else 0.024), .st = collar_st, .b0 = .chest, .w0 = 0.7, .b1 = .neck },
        .{ .center = Vec3.init(-0.004, y_neck + (if (is_gundam) @as(f32, 0.048) else 0.018), 0), .rx = sp.neck_rz * s + (if (is_gundam) @as(f32, 0.028) else 0.018), .rz = sp.neck_rx * s + (if (is_gundam) @as(f32, 0.028) else 0.018), .st = collar_st, .b0 = .neck, .w0 = 0.8, .b1 = .chest },
    };
    try mu.addLoftedTube(out, &collar_rings, segs, false, false);

    if (prof.outfit == .heavy_warden) {
        const st_acc_trim: mu.PartStyle = .{ .col = pal.trim, .metal = 0.86, .rough = 0.28, .ao = 0.95, .edge = 0.72, .mat_id = hs.MatId.anime_accent, .fam_id = hs.Fam.anime_metal };
        const w_belt = [_]mu.RingSpec{
            .{ .center = Vec3.init(0.008, y_waist - 0.022, 0), .rx = waist_rx * 1.07, .rz = waist_rz * 1.07, .st = st_drk, .b0 = .spine, .w0 = 0.7, .b1 = .hips },
            .{ .center = Vec3.init(0.010, y_waist + 0.018, 0), .rx = waist_rx * 1.06, .rz = waist_rz * 1.06, .st = st_drk, .b0 = .spine, .w0 = 0.75, .b1 = .chest },
        };
        try mu.addLoftedTube(out, &w_belt, segs, false, false);
        try mu.addBox(out, Vec3.init(waist_rx * 1.07, y_waist - 0.002, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.014, 0.022, 0.036 }, st_acc_trim, .spine);
        try mu.addBox(out, Vec3.init(waist_rx * 1.08, y_waist - 0.002, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.008, 0.008, 0.024 }, st_accent, .spine);
        const hip_l_pt = Vec3.init(waist_rx * 0.72, y_waist - 0.032, -waist_rz * 0.94);
        try mu.addBox(out, hip_l_pt, Vec3.init(0.85, 0, -0.52).norm(), Vec3.init(0, 1, 0), .{ 0.020, 0.068, 0.028 }, st_metal, .hips);
        try mu.addBox(out, hip_l_pt.add(Vec3.init(0.014, 0, -0.012)), Vec3.init(0.85, 0, -0.52).norm(), Vec3.init(0, 1, 0), .{ 0.008, 0.052, 0.006 }, st_accent, .hips);
    } else {
        const belt_rings = [_]mu.RingSpec{
            .{ .center = Vec3.init(0.006, y_iliac - 0.01, 0), .rx = waist_rx * 1.12, .rz = waist_rz * 1.12, .st = st_drk, .b0 = .spine, .w0 = 0.6, .b1 = .hips },
            .{ .center = Vec3.init(0.010, y_waist + 0.01, 0), .rx = waist_rx * 1.09, .rz = waist_rz * 1.09, .st = st_drk, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
            .{ .center = Vec3.init(0.010, y_waist + 0.032, 0), .rx = waist_rx * 1.10, .rz = waist_rz * 1.10, .st = st_trim, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
        };
        try mu.addLoftedTube(out, &belt_rings, segs, false, false);
        try mu.addBox(out, Vec3.init(waist_rx * 1.12, y_waist + 0.005, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.018, 0.038, 0.042 }, st_trim, .spine);
    }

    const sh_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.upper_arm_l)]);
    const el_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.forearm_l)]);
    const wr_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.hand_l)]);
    const sh_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.upper_arm_r)]);
    const el_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.forearm_r)]);
    const wr_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.hand_r)]);

    try addSleeveAndBracer(out, sh_l, el_l, wr_l, .arm_l, .fore_l, prof.outfit, st_pri, st_sec, st_armor, st_trim, limb_segs);
    try addSleeveAndBracer(out, sh_r, el_r, wr_r, .arm_r, .fore_r, prof.outfit, st_pri, st_sec, st_armor, st_trim, limb_segs);

    const hp_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.thigh_l)]);
    const kn_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.shin_l)]);
    const ak_l = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.foot_l)]);
    const hp_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.thigh_r)]);
    const kn_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.shin_r)]);
    const ak_r = hr.toGame(hr.game_joints[@intFromEnum(spec.Bone.foot_r)]);

    try addTrouserAndBoot(out, hp_l, kn_l, ak_l, .thigh_l, .shin_l, .foot_l, prof.outfit, sp, s, st_drk, st_armor, st_trim, limb_segs);
    try addTrouserAndBoot(out, hp_r, kn_r, ak_r, .thigh_r, .shin_r, .foot_r, prof.outfit, sp, s, st_drk, st_armor, st_trim, limb_segs);

    const st_plate: mu.PartStyle = .{ .col = mu.mix3(pal.metal, pal.cloth_drk, 0.4), .metal = 0.15, .rough = 0.62, .ao = 0.88, .edge = 0.55, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
    try addBattleSkirts(out, prof.outfit, y_hip, hip_rx, hip_rz, st_pri, st_drk, st_sec, st_plate);
    try addTeamCape(out, prof.outfit, y_clav, chest_rx, chest_rz, st_pri, st_metal, st_team, st_trim, st_accent);

    switch (prof.outfit) {
        .heavy_warden => {
            const st_dark_iron: mu.PartStyle = .{ .col = pal.metal, .metal = 0.38, .rough = 0.42, .ao = 0.90, .edge = 0.66, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_metal };
            const st_acc_trim: mu.PartStyle = .{ .col = pal.trim, .metal = 0.72, .rough = 0.32, .ao = 0.94, .edge = 0.74, .mat_id = hs.MatId.anime_accent, .fam_id = hs.Fam.anime_metal };
            const st_plate_sec: mu.PartStyle = .{ .col = pal.metal, .metal = 0.46, .rough = 0.38, .ao = 0.92, .edge = 0.70, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };

            const col_rim = [_]mu.RingSpec{
                .{ .center = Vec3.init(-0.003, y_neck + 0.022, 0), .rx = sp.neck_rz * s + 0.022, .rz = sp.neck_rx * s + 0.022, .st = st_acc_trim, .b0 = .neck, .w0 = 0.8, .b1 = .chest },
                .{ .center = Vec3.init(-0.004, y_neck + 0.032, 0), .rx = sp.neck_rz * s + 0.021, .rz = sp.neck_rx * s + 0.021, .st = st_acc_trim, .b0 = .neck, .w0 = 0.8, .b1 = .chest },
            };
            try mu.addLoftedTube(out, &col_rim, segs, false, false);

            const chest_shell = [_]mu.RingSpec{
                .{ .center = Vec3.init(0.014, y_under + 0.005, 0), .rx = chest_rx * 1.04, .rz = chest_rz * 1.02, .st = st_plate_sec, .b0 = .chest, .w0 = 0.85, .b1 = .spine },
                .{ .center = Vec3.init(0.022, y_bust + 0.010, 0), .rx = chest_rx * 1.12, .rz = chest_rz * 1.08, .st = st_plate_sec, .b0 = .chest },
                .{ .center = Vec3.init(0.008, y_clav - 0.010, 0), .rx = chest_rx * 0.96, .rz = chest_rz * 0.96, .st = st_plate_sec, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
            };
            try mu.addLoftedTube(out, &chest_shell, 8, false, false);
            try mu.addBox(out, Vec3.init(chest_rx * 1.06, y_bust + 0.005, 0), Vec3.init(1, 0.14, 0).norm(), Vec3.init(0, 1, 0), .{ 0.036, 0.088, 0.048 }, st_drk, .chest);
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                try mu.addBox(out, Vec3.init(chest_rx * 1.06, y_bust + 0.014, sd * 0.098), Vec3.init(0.92, 0.08, sd * 0.36).norm(), Vec3.init(0, 1, 0), .{ 0.016, 0.034, 0.038 }, st_acc_trim, .chest);
                try mu.addOrientedPrism(out, Vec3.init(chest_rx * 0.94, y_clav - 0.008, sd * 0.052), Vec3.init(chest_rx * 1.08, y_under + 0.014, sd * 0.132), Vec3.init(1, 0, 0), .{ 0.006, 0.006 }, .{ 0.005, 0.005 }, 4, st_acc_trim, .chest);
                try mu.addBox(out, Vec3.init(chest_rx * 1.02, y_clav - 0.014, sd * 0.094), Vec3.init(0.92, 0.1, sd * 0.36).norm(), Vec3.init(0, 1, 0), .{ 0.008, 0.009, 0.009 }, st_accent, .chest);
            }
            try mu.addBox(out, Vec3.init(chest_rx * 1.16, y_bust + 0.005, 0), Vec3.init(1, 0.14, 0).norm(), Vec3.init(0, 1, 0), .{ 0.008, 0.072, 0.007 }, st_accent, .chest);
            try mu.addBox(out, Vec3.init(chest_rx * 1.02, y_clav - 0.014, 0), Vec3.init(1, 0.15, 0), Vec3.init(0, 1, 0), .{ 0.009, 0.014, 0.026 }, st_accent, .chest);
            try mu.addOrientedPrism(out, wr_l.add(Vec3.init(0.056, 0.020, -0.012)), wr_l.add(Vec3.init(0.056, 0.115, -0.012)), Vec3.init(1, 0, 0), .{ 0.006, 0.006 }, .{ 0.006, 0.006 }, 4, st_accent, .fore_l);

            const p_shl = Vec3.init(sh_l.x, sh_l.y + 0.044, sh_l.z - 0.044);
            try mu.addOrientedPrism(out, p_shl.add(Vec3.init(0, -0.055, 0.022)), p_shl.add(Vec3.init(0, 0.056, -0.072)), Vec3.init(1, 0, 0), .{ 0.118, 0.128 }, .{ 0.078, 0.088 }, 6, st_plate_sec, .shell_l);
            try mu.addOrientedPrism(out, p_shl.add(Vec3.init(0, -0.068, -0.028)), p_shl.add(Vec3.init(0, -0.005, -0.088)), Vec3.init(1, 0, 0), .{ 0.116, 0.078 }, .{ 0.088, 0.052 }, 4, st_drk, .shell_l);
            try mu.addBox(out, p_shl.add(Vec3.init(0.048, 0.034, -0.064)), Vec3.init(0.32, 0.35, -0.88).norm(), Vec3.init(0, 1, 0), .{ 0.038, 0.008, 0.026 }, st_accent, .shell_l);
            try mu.addOrientedPrism(out, p_shl.add(Vec3.init(0.008, 0.052, -0.012)), p_shl.add(Vec3.init(-0.026, 0.205, -0.098)), Vec3.init(1, 0, 0), .{ 0.048, 0.014 }, .{ 0.007, 0.004 }, 4, st_plate_sec, .shell_l);

            const p_shr = Vec3.init(sh_r.x, sh_r.y + 0.032, sh_r.z + 0.024);
            try mu.addOrientedPrism(out, p_shr.add(Vec3.init(0, -0.036, -0.010)), p_shr.add(Vec3.init(0, 0.042, 0.056)), Vec3.init(1, 0, 0), .{ 0.096, 0.094 }, .{ 0.064, 0.062 }, 6, st_plate_sec, .shell_r);
            try mu.addBox(out, p_shr.add(Vec3.init(0.044, 0.014, 0.048)), Vec3.init(0.6, 0.3, 0.74).norm(), Vec3.init(0, 1, 0), .{ 0.008, 0.010, 0.010 }, st_accent, .shell_r);

            const shield_specs = [6]struct { ang: f32, r: f32, dy: f32, w: f32, h: f32 }{
                .{ .ang = -1.48, .r = 0.72, .dy = 0.02, .w = 0.092, .h = 0.210 },
                .{ .ang = -1.92, .r = 0.65, .dy = 0.24, .w = 0.084, .h = 0.188 },
                .{ .ang = -2.24, .r = 0.66, .dy = -0.18, .w = 0.080, .h = 0.172 },
                .{ .ang = 2.18, .r = 0.48, .dy = 0.14, .w = 0.072, .h = 0.158 },
                .{ .ang = 2.56, .r = 0.52, .dy = -0.04, .w = 0.076, .h = 0.168 },
                .{ .ang = 2.86, .r = 0.50, .dy = -0.22, .w = 0.068, .h = 0.145 },
            };
            for (shield_specs, 0..) |sh, si| {
                const sc = Vec3.init(@cos(sh.ang) * sh.r, y_waist + 0.08 + sh.dy, @sin(sh.ang) * sh.r);
                const out_n = Vec3.init(@cos(sh.ang), 0.06, @sin(sh.ang)).norm();
                const sb: GameBone = @enumFromInt(@intFromEnum(GameBone.shell0) + si);
                try mu.addDiamondShield(out, sc, out_n, Vec3.init(0, 1, 0), sh.w, sh.h, 0.022, st_dark_iron, st_acc_trim, st_accent, sb);
            }
        },
        .agile_ash => {
            const st_recon_arm: mu.PartStyle = .{ .col = pal.metal, .metal = 0.48, .rough = 0.36, .ao = 0.92, .edge = 0.70, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
            const ash_chest = [_]mu.RingSpec{
                .{ .center = Vec3.init(0.012, y_under + 0.004, 0), .rx = chest_rx * 1.02, .rz = chest_rz * 1.00, .st = st_recon_arm, .b0 = .chest, .w0 = 0.85, .b1 = .spine },
                .{ .center = Vec3.init(0.018, y_bust + 0.008, 0), .rx = chest_rx * 1.08, .rz = chest_rz * 1.05, .st = st_recon_arm, .b0 = .chest },
                .{ .center = Vec3.init(0.006, y_clav - 0.010, 0), .rx = chest_rx * 0.94, .rz = chest_rz * 0.94, .st = st_recon_arm, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
            };
            try mu.addLoftedTube(out, &ash_chest, 8, false, false);
            try mu.addBox(out, Vec3.init(chest_rx * 1.04, y_bust + 0.010, 0), Vec3.init(1, 0.14, 0).norm(), Vec3.init(0, 1, 0), .{ 0.028, 0.072, 0.038 }, st_drk, .chest);
            try mu.addBox(out, Vec3.init(chest_rx * 1.12, y_bust + 0.010, 0), Vec3.init(1, 0.14, 0).norm(), Vec3.init(0, 1, 0), .{ 0.007, 0.068, 0.006 }, st_accent, .chest);
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                try mu.addBox(out, Vec3.init(chest_rx * 0.98, y_clav - 0.012, sd * 0.076), Vec3.init(0.92, 0.1, sd * 0.35).norm(), Vec3.init(0, 1, 0), .{ 0.008, 0.008, 0.008 }, st_accent, .chest);
            }
            const asl = Vec3.init(sh_l.x, sh_l.y + 0.030, sh_l.z - 0.032);
            try mu.addOrientedPrism(out, asl.add(Vec3.init(0, -0.038, 0.014)), asl.add(Vec3.init(0, 0.040, -0.058)), Vec3.init(1, 0, 0), .{ 0.096, 0.092 }, .{ 0.062, 0.060 }, 6, st_recon_arm, .shell_l);
            try mu.addOrientedPrism(out, asl.add(Vec3.init(0.0, 0.036, -0.022)), asl.add(Vec3.init(-0.038, 0.165, -0.095)), Vec3.init(1, 0, 0), .{ 0.042, 0.012 }, .{ 0.005, 0.004 }, 4, st_recon_arm, .shell_l);
            try mu.addBox(out, asl.add(Vec3.init(0.040, 0.022, -0.048)), Vec3.init(0.3, 0.3, -0.9).norm(), Vec3.init(0, 1, 0), .{ 0.028, 0.007, 0.014 }, st_accent, .shell_l);
            const asr = Vec3.init(sh_r.x, sh_r.y + 0.024, sh_r.z + 0.020);
            try mu.addOrientedPrism(out, asr.add(Vec3.init(0, -0.028, -0.008)), asr.add(Vec3.init(0, 0.032, 0.044)), Vec3.init(1, 0, 0), .{ 0.080, 0.076 }, .{ 0.052, 0.050 }, 6, st_recon_arm, .shell_r);
            const b0 = Vec3.init(-chest_rx * 1.15, y_waist + 0.02, -0.18);
            const b1 = Vec3.init(-chest_rx * 1.18, y_clav + 0.28, 0.20);
            try mu.addOctPrism(out, b0, b1, .{ 0.022, 0.016 }, .{ 0.020, 0.014 }, 4, st_drk, .chest);
            try mu.addOctPrism(out, b0.add(Vec3.init(-0.016, 0.04, 0.04)), b1.add(Vec3.init(-0.016, -0.02, -0.02)), .{ 0.006, 0.005 }, .{ 0.006, 0.005 }, 4, st_accent, .chest);
            try mu.addBox(out, b1, Vec3.init(-1, 0, 0), Vec3.init(0, 1, 0), .{ 0.012, 0.036, 0.020 }, st_trim, .chest);
        },
        .warlord_aatrox => {
            try mu.addOctPrism(out, Vec3.init(chest_rx * 0.74, y_under, 0), Vec3.init(chest_rx * 0.82, y_clav - 0.02, 0), .{ chest_rx * 0.22, chest_rz * 0.72 }, .{ chest_rx * 0.17, chest_rz * 0.58 }, 6, st_armor, .chest);
            try mu.addBox(out, Vec3.init(chest_rx * 0.99, y_bust + 0.01, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.016, 0.042, 0.028 }, st_accent, .chest);

            const sc_l = Vec3.init(sh_l.x, sh_l.y + 0.032, sh_l.z - 0.035);
            try mu.addOctPrism(out, sc_l.add(Vec3.init(0, -0.02, 0.02)), sc_l.add(Vec3.init(0, 0.055, -0.04)), .{ 0.125, 0.135 }, .{ 0.082, 0.092 }, 6, st_armor, .shell_l);
            try mu.addOctPrism(out, sc_l.add(Vec3.init(0, 0.04, -0.06)), sc_l.add(Vec3.init(-0.04, 0.21, -0.17)), .{ 0.028, 0.016 }, .{ 0.005, 0.005 }, 4, st_trim, .shell_l);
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
        .heavy_warden => 0.082,
        .heavy_darius, .overlord_mordekaiser, .beast_volibear, .sett_coat => 0.096,
        .agile_ash, .agile_riven, .duelist_fiora, .dancer_irelia, .wire_camille => 0.075,
        .warlord_aatrox => 0.090,
    };
    const r_el: f32 = switch (outfit) {
        .heavy_warden => 0.068,
        .heavy_darius, .overlord_mordekaiser, .beast_volibear, .sett_coat => 0.078,
        .agile_ash, .agile_riven, .duelist_fiora, .dancer_irelia, .wire_camille => 0.063,
        .warlord_aatrox => 0.080,
    };
    const r_wr: f32 = if (outfit == .heavy_warden) 0.048 else 0.054;

    if (outfit == .heavy_warden or outfit == .agile_ash) {
        const cuff_p = el.add(wr.sub(el).mul(0.22));
        const st_arm_plate: mu.PartStyle = .{ .col = st_metal.col, .metal = 0.44, .rough = 0.38, .ao = 0.90, .edge = 0.68, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
        const sleeve_rings = [_]mu.RingSpec{
            .{ .center = sh.add(Vec3.init(0, 0.02, 0)), .rx = r_sh * 1.04, .rz = r_sh * 1.04, .st = st_pri, .b0 = b_arm },
            .{ .center = el.add(Vec3.init(0, 0.02, 0)), .rx = r_el * 1.04, .rz = r_el * 1.04, .st = st_pri, .b0 = b_arm, .w0 = 0.5, .b1 = b_fore },
            .{ .center = cuff_p, .rx = r_el * 0.92, .rz = r_el * 0.92, .st = st_pri, .b0 = b_fore },
        };
        try mu.addLoftedTube(out, &sleeve_rings, 8, false, false);
        const bracer_rings = [_]mu.RingSpec{
            .{ .center = cuff_p, .rx = r_el * 1.12, .rz = r_el * 1.12, .st = st_arm_plate, .b0 = b_fore },
            .{ .center = wr.add(Vec3.init(0, 0.010, 0)), .rx = r_wr * 1.16, .rz = r_wr * 1.16, .st = st_arm_plate, .b0 = b_fore, .w0 = 0.88, .b1 = b_arm },
        };
        try mu.addLoftedTube(out, &bracer_rings, 6, false, false);
        const cuff_band = [_]mu.RingSpec{
            .{ .center = cuff_p.add(wr.sub(el).mul(-0.04)), .rx = r_el * 1.16, .rz = r_el * 1.16, .st = st_trim, .b0 = b_fore },
            .{ .center = cuff_p.add(wr.sub(el).mul(0.06)), .rx = r_el * 1.18, .rz = r_el * 1.18, .st = st_trim, .b0 = b_fore },
        };
        try mu.addLoftedTube(out, &cuff_band, 6, false, false);
        return;
    }

    const sleeve_rings = [_]mu.RingSpec{
        .{ .center = sh.add(Vec3.init(0, 0.02, 0)), .rx = r_sh, .rz = r_sh, .st = st_pri, .b0 = b_arm },
        .{ .center = el.add(Vec3.init(0, 0.03, 0)), .rx = r_el, .rz = r_el, .st = st_pri, .b0 = b_arm, .w0 = 0.5, .b1 = b_fore },
        .{ .center = el.add(wr.sub(el).mul(0.25)), .rx = r_el * 0.86, .rz = r_el * 0.86, .st = st_sec, .b0 = b_fore },
    };
    try mu.addLoftedTube(out, &sleeve_rings, segs, false, false);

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
    outfit: hs.OutfitStyle,
    sp: spec.CharSpec,
    s: f32,
    st_drk: mu.PartStyle,
    st_metal: mu.PartStyle,
    st_trim: mu.PartStyle,
    segs: usize,
) !void {
    const r_th = @max(sp.thigh_rx, sp.thigh_rz) * s + (if (outfit == .heavy_warden) @as(f32, 0.018) else 0.024);
    const r_kn = sp.knee_r * s + (if (outfit == .heavy_warden) @as(f32, 0.014) else 0.020);
    const r_ca = @max(sp.calf_rx, sp.calf_rz) * s + (if (outfit == .heavy_warden) @as(f32, 0.016) else 0.021);
    const r_ak = @max(sp.ankle_rx, sp.ankle_rz) * s + (if (outfit == .heavy_warden) @as(f32, 0.014) else 0.018);

    if (outfit == .heavy_warden or outfit == .agile_ash) {
        const trouser_rings = [_]mu.RingSpec{
            .{ .center = kn.add(Vec3.init(0, -0.02, 0)), .rx = r_kn * 1.04, .rz = r_kn * 1.04, .st = st_drk, .b0 = b_shin, .w0 = 0.4, .b1 = b_thigh },
            .{ .center = hp.add(Vec3.init(0, -0.02, 0)), .rx = r_th * 1.08, .rz = r_th * 1.06, .st = st_drk, .b0 = b_thigh },
        };
        try mu.addLoftedTube(out, &trouser_rings, 8, false, false);

        const st_greave: mu.PartStyle = .{ .col = st_metal.col, .metal = 0.44, .rough = 0.38, .ao = 0.90, .edge = 0.70, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
        const boot_rings = [_]mu.RingSpec{
            .{ .center = ak, .rx = r_ak * 1.24, .rz = r_ak * 1.20, .st = st_greave, .b0 = b_shin, .w0 = 0.85, .b1 = b_foot },
            .{ .center = ak.add(kn.sub(ak).mul(0.55)), .rx = r_ca * 1.26, .rz = r_ca * 1.18, .st = st_greave, .b0 = b_shin },
            .{ .center = kn.add(Vec3.init(0.014, 0.024, 0)), .rx = r_kn * 1.24, .rz = r_kn * 1.14, .st = st_greave, .b0 = b_shin, .w0 = 0.75, .b1 = b_thigh },
        };
        try mu.addLoftedTube(out, &boot_rings, 6, false, false);
        try mu.addOrientedPrism(out, kn.add(Vec3.init(r_kn * 1.04, -0.08, 0)), kn.add(Vec3.init(r_kn * 1.32, 0.095, 0)), Vec3.init(1, 0, 0), .{ 0.026, 0.056 }, .{ 0.012, 0.022 }, 4, st_greave, b_shin);
        const foot_b = Vec3.init(ak.x + 0.020, ak.y * 0.48, ak.z);
        const foot_t = Vec3.init(ak.x + sp.foot_len * s * 0.96, ak.y * 0.30, ak.z);
        try mu.addOrientedPrism(out, foot_b, foot_t, Vec3.init(0, 1, 0), .{ ak.y * 0.54, r_ak * 1.30 }, .{ ak.y * 0.28, r_ak * 0.88 }, 4, st_drk, b_foot);
        try mu.addBox(out, foot_b.add(Vec3.init(0.065, 0.022, 0)), Vec3.init(1, -0.18, 0).norm(), Vec3.init(0, 1, 0), .{ 0.068, 0.032, r_ak * 1.12 }, st_greave, b_foot);
        return;
    }

    const leg_rings = [_]mu.RingSpec{
        .{ .center = ak, .rx = r_ak * 1.08, .rz = r_ak * 1.08, .st = st_metal, .b0 = b_shin, .w0 = 0.85, .b1 = b_foot },
        .{ .center = ak.add(kn.sub(ak).mul(0.45)), .rx = r_ca * 1.05, .rz = r_ca * 1.05, .st = st_metal, .b0 = b_shin },
        .{ .center = ak.add(kn.sub(ak).mul(0.55)), .rx = r_ca * 1.12, .rz = r_ca * 1.12, .st = st_trim, .b0 = b_shin },
        .{ .center = kn, .rx = r_kn, .rz = r_kn, .st = st_drk, .b0 = b_shin, .w0 = 0.5, .b1 = b_thigh },
        .{ .center = hp.add(Vec3.init(0, -0.02, 0)), .rx = r_th, .rz = r_th, .st = st_drk, .b0 = b_thigh },
    };
    try mu.addLoftedTube(out, &leg_rings, segs, false, false);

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
    const Tone = enum { pri, drk, trim, armor };
    const P = struct { a: f32, w: f32, l: f32, fl: f32 = 0.10, t: f32 = 0.014, y: f32 = 0, tone: Tone = .pri };
    const panels: []const P = switch (outfit) {
        .heavy_warden => &.{
            .{ .a = -0.36, .w = 0.085, .l = 0.24, .fl = 0.03, .t = 0.012, .tone = .pri },
            .{ .a = 0.36, .w = 0.085, .l = 0.24, .fl = 0.03, .t = 0.012, .tone = .pri },
            .{ .a = -1.42, .w = 0.095, .l = 0.28, .fl = 0.05, .t = 0.012, .tone = .pri },
            .{ .a = 1.42, .w = 0.095, .l = 0.28, .fl = 0.05, .t = 0.012, .tone = .pri },
            .{ .a = pi, .w = 0.16, .l = 0.34, .fl = 0.05, .t = 0.012, .tone = .drk },
        },
        .heavy_darius => &.{
            .{ .a = pi, .w = 0.22, .l = 0.40, .fl = 0.12, .tone = .drk },
            .{ .a = -0.40, .w = 0.14, .l = 0.26, .fl = 0.20, .t = 0.034, .tone = .armor },
            .{ .a = 0.48, .w = 0.12, .l = 0.22, .fl = 0.20, .t = 0.034, .tone = .armor },
            .{ .a = -1.60, .w = 0.17, .l = 0.30, .fl = 0.24, .t = 0.034, .tone = .armor },
            .{ .a = 1.55, .w = 0.15, .l = 0.27, .fl = 0.22, .t = 0.034, .tone = .armor },
            .{ .a = -1.60, .w = 0.13, .l = 0.20, .fl = 0.28, .t = 0.024, .y = 0.10, .tone = .trim },
        },
        .overlord_mordekaiser => &.{
            .{ .a = 0.0, .w = 0.14, .l = 0.66, .fl = 0.20, .tone = .drk },
            .{ .a = pi, .w = 0.24, .l = 0.72, .fl = 0.24, .tone = .drk },
            .{ .a = -1.45, .w = 0.18, .l = 0.64, .fl = 0.28, .t = 0.028, .tone = .armor },
            .{ .a = 1.50, .w = 0.17, .l = 0.60, .fl = 0.26, .t = 0.028, .tone = .armor },
            .{ .a = -0.70, .w = 0.13, .l = 0.40, .fl = 0.22, .t = 0.032, .y = 0.06, .tone = .armor },
            .{ .a = 2.30, .w = 0.14, .l = 0.44, .fl = 0.22, .t = 0.032, .y = 0.06, .tone = .armor },
        },
        .agile_ash => &.{
            .{ .a = 0.25, .w = 0.10, .l = 0.20, .fl = 0.06 },
            .{ .a = pi, .w = 0.14, .l = 0.26, .fl = 0.06, .tone = .drk },
            .{ .a = 2.70, .w = 0.05, .l = 0.48, .fl = 0.10, .t = 0.010 },
        },
        .agile_riven => &.{
            .{ .a = -1.50, .w = 0.12, .l = 0.52, .fl = 0.12 },
            .{ .a = 0.20, .w = 0.09, .l = 0.16, .fl = 0.05, .tone = .trim },
            .{ .a = pi, .w = 0.12, .l = 0.18, .fl = 0.05, .tone = .drk },
        },
        .wire_camille => &.{
            .{ .a = pi - 0.30, .w = 0.05, .l = 0.58, .fl = 0.08, .t = 0.010, .tone = .drk },
            .{ .a = pi + 0.30, .w = 0.05, .l = 0.50, .fl = 0.08, .t = 0.010, .tone = .drk },
        },
        .sett_coat => &.{
            .{ .a = 0.0, .w = 0.16, .l = 0.18, .fl = 0.08, .t = 0.022, .tone = .trim },
            .{ .a = pi, .w = 0.18, .l = 0.22, .fl = 0.08, .tone = .drk },
            .{ .a = -1.55, .w = 0.13, .l = 0.20, .fl = 0.10 },
            .{ .a = 1.55, .w = 0.13, .l = 0.17, .fl = 0.10 },
        },
        .warlord_aatrox => &.{
            .{ .a = -0.32, .w = 0.10, .l = 0.86, .fl = 0.14 },
            .{ .a = 0.36, .w = 0.09, .l = 0.80, .fl = 0.14 },
            .{ .a = pi, .w = 0.22, .l = 0.94, .fl = 0.20, .tone = .drk },
            .{ .a = -1.55, .w = 0.15, .l = 0.88, .fl = 0.20 },
            .{ .a = 1.55, .w = 0.14, .l = 0.84, .fl = 0.18 },
            .{ .a = 0.0, .w = 0.06, .l = 0.30, .fl = 0.04, .t = 0.018, .tone = .trim },
        },
        .duelist_fiora => &.{
            .{ .a = pi - 0.24, .w = 0.07, .l = 0.86, .fl = 0.05, .tone = .drk },
            .{ .a = pi + 0.24, .w = 0.07, .l = 0.86, .fl = 0.05, .tone = .drk },
            .{ .a = -1.55, .w = 0.10, .l = 0.14, .fl = 0.04 },
            .{ .a = 1.55, .w = 0.10, .l = 0.14, .fl = 0.04 },
        },
        .dancer_irelia => &.{
            .{ .a = 0.0, .w = 0.12, .l = 0.40, .fl = 0.32, .tone = .trim },
            .{ .a = 1.05, .w = 0.13, .l = 0.46, .fl = 0.34 },
            .{ .a = 2.10, .w = 0.13, .l = 0.50, .fl = 0.36, .tone = .drk },
            .{ .a = pi, .w = 0.14, .l = 0.54, .fl = 0.36 },
            .{ .a = -2.10, .w = 0.13, .l = 0.48, .fl = 0.36, .tone = .drk },
            .{ .a = -1.05, .w = 0.13, .l = 0.44, .fl = 0.34 },
        },
        .beast_volibear => &.{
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
    st_pri: mu.PartStyle,
    st_metal: mu.PartStyle,
    st_team: mu.PartStyle,
    st_trim: mu.PartStyle,
    st_accent: mu.PartStyle,
) !void {
    if (outfit == .heavy_warden or outfit == .agile_ash) {
        const is_heavy = outfit == .heavy_warden;
        const st_shell: mu.PartStyle = .{ .col = st_metal.col, .metal = 0.44, .rough = 0.38, .ao = 0.92, .edge = 0.70, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };
        const st_team_wing: mu.PartStyle = .{ .col = st_pri.col, .metal = 0.32, .rough = 0.44, .ao = 0.94, .edge = 0.68, .mat_id = hs.MatId.anime_cloth_team, .fam_id = hs.Fam.anime_cloth, .team_frac = 0.88 };
        try mu.addBox(out, Vec3.init(-chest_rx - 0.075, y_clav - 0.06, 0), Vec3.init(-1, 0.12, 0).norm(), Vec3.init(0, 1, 0), .{ 0.075, 0.145, chest_rz * 0.76 }, st_pri, .chest);
        try mu.addBox(out, Vec3.init(-chest_rx - 0.145, y_clav - 0.06, 0), Vec3.init(-1, 0.12, 0).norm(), Vec3.init(0, 1, 0), .{ 0.012, 0.105, 0.016 }, st_accent, .chest);

        const Wing = struct { side: f32, len: f32, spread: f32, w0: f32, w1: f32, lift: f32 };
        const wings = if (is_heavy) [2]Wing{
            .{ .side = -1.0, .len = 0.96, .spread = 0.36, .w0 = 0.12, .w1 = 0.16, .lift = 0.16 },
            .{ .side = 1.0, .len = 0.78, .spread = 0.24, .w0 = 0.09, .w1 = 0.11, .lift = 0.10 },
        } else [2]Wing{
            .{ .side = -1.0, .len = 0.92, .spread = 0.32, .w0 = 0.075, .w1 = 0.045, .lift = 0.22 },
            .{ .side = 1.0, .len = 0.84, .spread = 0.28, .w0 = 0.065, .w1 = 0.038, .lift = 0.18 },
        };
        const steps = 5;
        for (wings) |wg| {
            var nodes: [steps]mu.TwoFaceNode = undefined;
            for (0..steps) |i| {
                const f = @as(f32, @floatFromInt(i)) / @as(f32, steps - 1);
                const drop = f * wg.len - wg.lift * (1.0 - f);
                const back = -chest_rx - 0.12 - 0.34 * f;
                const z_pos = wg.side * (chest_rz * 0.62 + wg.spread * f);
                const w = wg.w0 + (wg.w1 - wg.w0) * f;
                const b: GameBone = @enumFromInt(@intFromEnum(GameBone.cape0) + i);
                const b_prev: GameBone = if (i == 0) .chest else @enumFromInt(@intFromEnum(GameBone.cape0) + i - 1);
                const r_dir = Vec3.init(wg.side * 0.42, 0.12, 0.90).norm();
                nodes[i] = .{
                    .p = Vec3.init(back, y_clav + 0.04 - drop, z_pos),
                    .right = r_dir,
                    .half_w = w,
                    .thick = 0.022 * (1.0 - 0.35 * f),
                    .st_front = if (i == 0 or i == 1) st_shell else st_team_wing,
                    .st_back = st_team,
                    .st_edge = st_shell,
                    .b0 = b,
                    .w0 = if (i == 0) 0.78 else 0.84,
                    .b1 = b_prev,
                    .arch = 0.02 * f,
                };
            }
            try mu.addTwoFaceRibbon(out, &nodes);
        }
        return;
    }

    const CapeCfg = struct { w0: f32, w1: f32, len: f32, z_off: f32 };
    const cfg: CapeCfg = switch (outfit) {
        .heavy_warden => .{ .w0 = 0.16, .w1 = 0.24, .len = 0.86, .z_off = -0.08 },
        .heavy_darius => .{ .w0 = 0.17, .w1 = 0.26, .len = 0.78, .z_off = -0.10 },
        .overlord_mordekaiser => .{ .w0 = 0.18, .w1 = 0.28, .len = 0.98, .z_off = -0.06 },
        .agile_ash => .{ .w0 = 0.05, .w1 = 0.07, .len = 1.05, .z_off = 0.12 },
        .agile_riven => .{ .w0 = 0.05, .w1 = 0.065, .len = 0.95, .z_off = -0.12 },
        .wire_camille => .{ .w0 = 0.045, .w1 = 0.06, .len = 1.12, .z_off = 0.10 },
        .sett_coat => .{ .w0 = 0.20, .w1 = 0.25, .len = 0.34, .z_off = -0.10 },
        .warlord_aatrox => .{ .w0 = 0.15, .w1 = 0.22, .len = 1.05, .z_off = -0.09 },
        .duelist_fiora => .{ .w0 = 0.12, .w1 = 0.15, .len = 0.40, .z_off = 0.08 },
        .dancer_irelia => .{ .w0 = 0.06, .w1 = 0.09, .len = 1.15, .z_off = 0.00 },
        .beast_volibear => .{ .w0 = 0.15, .w1 = 0.24, .len = 0.56, .z_off = -0.09 },
    };

    const steps = 5;
    var nodes: [steps]mu.RibbonNode = undefined;
    for (0..steps) |i| {
        const f = @as(f32, @floatFromInt(i)) / @as(f32, steps - 1);
        const drop = f * cfg.len;
        const back = -chest_rx - 0.04 - 0.16 * @min(1, cfg.len / 0.8) * f - 0.03 * @sin(f * std.math.pi);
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
}
