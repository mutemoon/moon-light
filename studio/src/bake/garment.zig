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

    // Stand inner cross-collar (素白里衣立领; Warden V3 wears matte-black Mandarin standing collar with bronze edge)
    const collar_st = if (prof.outfit == .heavy_warden) st_pri else st_sec;
    const collar_rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(0.002, y_clav - 0.01, 0), .rx = sp.neck_rz * s + 0.024, .rz = sp.neck_rx * s + 0.024, .st = collar_st, .b0 = .chest, .w0 = 0.7, .b1 = .neck },
        .{ .center = Vec3.init(-0.004, y_neck + (if (prof.outfit == .heavy_warden) @as(f32, 0.030) else 0.018), 0), .rx = sp.neck_rz * s + 0.018, .rz = sp.neck_rx * s + 0.018, .st = collar_st, .b0 = .neck, .w0 = 0.8, .b1 = .chest },
    };
    try mu.addLoftedTube(out, &collar_rings, segs, false, false);

    // Wide martial sash / belt (腰封 + 金属带扣; Warden V3 uses sleek tailored obsidian belt with bronze diamond buckle)
    if (prof.outfit == .heavy_warden) {
        const st_acc_trim: mu.PartStyle = .{ .col = pal.trim, .metal = 0.86, .rough = 0.28, .ao = 0.95, .edge = 0.72, .mat_id = hs.MatId.anime_accent, .fam_id = hs.Fam.anime_metal };
        const w_belt = [_]mu.RingSpec{
            .{ .center = Vec3.init(0.008, y_waist - 0.022, 0), .rx = waist_rx * 1.07, .rz = waist_rz * 1.07, .st = st_drk, .b0 = .spine, .w0 = 0.7, .b1 = .hips },
            .{ .center = Vec3.init(0.010, y_waist + 0.018, 0), .rx = waist_rx * 1.06, .rz = waist_rz * 1.06, .st = st_drk, .b0 = .spine, .w0 = 0.75, .b1 = .chest },
        };
        try mu.addLoftedTube(out, &w_belt, segs, false, false);
        // Sculpted diamond bronze belt buckle + two side clasp bars
        try mu.addFacetedGem(out, Vec3.init(waist_rx * 1.07, y_waist - 0.002, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), 0.036, 0.028, 0.016, st_acc_trim, .spine);
        try mu.addBox(out, Vec3.init(waist_rx * 1.02, y_waist - 0.002, -0.068), Vec3.init(0.92, 0, -0.38), Vec3.init(0, 1, 0), .{ 0.009, 0.012, 0.022 }, st_acc_trim, .spine);
        try mu.addBox(out, Vec3.init(waist_rx * 1.02, y_waist - 0.002, 0.068), Vec3.init(0.92, 0, 0.38), Vec3.init(0, 1, 0), .{ 0.009, 0.012, 0.022 }, st_acc_trim, .spine);
        // Asymmetric left-hip bronze chain & black silk tassel (matching V3 concept!)
        const hip_l_pt = Vec3.init(waist_rx * 0.72, y_waist - 0.018, -waist_rz * 0.92);
        try mu.addOrientedPrism(out, hip_l_pt, hip_l_pt.add(Vec3.init(-0.04, -0.11, -0.05)), Vec3.init(1, 0, 0), .{ 0.006, 0.006 }, .{ 0.005, 0.005 }, 6, st_acc_trim, .hips);
        try mu.addOrientedPrism(out, hip_l_pt.add(Vec3.init(0.01, -0.01, 0.02)), hip_l_pt.add(Vec3.init(0.01, -0.20, 0.00)), Vec3.init(1, 0, 0), .{ 0.008, 0.008 }, .{ 0.018, 0.014 }, 6, st_drk, .hips);
    } else {
        const belt_rings = [_]mu.RingSpec{
            .{ .center = Vec3.init(0.006, y_iliac - 0.01, 0), .rx = waist_rx * 1.12, .rz = waist_rz * 1.12, .st = st_drk, .b0 = .spine, .w0 = 0.6, .b1 = .hips },
            .{ .center = Vec3.init(0.010, y_waist + 0.01, 0), .rx = waist_rx * 1.09, .rz = waist_rz * 1.09, .st = st_drk, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
            .{ .center = Vec3.init(0.010, y_waist + 0.032, 0), .rx = waist_rx * 1.10, .rz = waist_rz * 1.10, .st = st_trim, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
        };
        try mu.addLoftedTube(out, &belt_rings, segs, false, false);
        try mu.addBox(out, Vec3.init(waist_rx * 1.12, y_waist + 0.005, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.018, 0.038, 0.042 }, st_trim, .spine);
    }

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

    try addTrouserAndBoot(out, hp_l, kn_l, ak_l, .thigh_l, .shin_l, .foot_l, prof.outfit, sp, s, st_drk, st_armor, st_trim, limb_segs);
    try addTrouserAndBoot(out, hp_r, kn_r, ak_r, .thigh_r, .shin_r, .foot_r, prof.outfit, sp, s, st_drk, st_armor, st_trim, limb_segs);

    // 4. Dynamic Skirts (skirt_f/b/l/r) & Team Cape / Sash (cape0..4)
    // Skirt plates stay matte and dark: the chest and weapon keep the highlights (art.md 细节集中).
    const st_plate: mu.PartStyle = .{ .col = mu.mix3(pal.metal, pal.cloth_drk, 0.4), .metal = 0.15, .rough = 0.62, .ao = 0.88, .edge = 0.55, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
    try addBattleSkirts(out, prof.outfit, y_hip, hip_rx, hip_rz, st_pri, st_drk, st_sec, st_plate);
    try addTeamCape(out, prof.outfit, y_clav, chest_rx, chest_rz, st_pri, st_team, st_trim);

    // 5. Outfit-specific hero armor / signature attachments
    switch (prof.outfit) {
        .heavy_warden => {
            // V3 Korean-anime tailored obsidian Mandarin coat details + champagne-bronze mountain pauldrons + 6 diamond shields
            const st_dark_iron: mu.PartStyle = .{ .col = pal.metal, .metal = 0.40, .rough = 0.44, .ao = 0.90, .edge = 0.64, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_metal };
            const st_acc_trim: mu.PartStyle = .{ .col = pal.trim, .metal = 0.86, .rough = 0.28, .ao = 0.95, .edge = 0.72, .mat_id = hs.MatId.anime_accent, .fam_id = hs.Fam.anime_metal };
            const st_bronze_sec: mu.PartStyle = .{ .col = pal.trim, .metal = 0.84, .rough = 0.30, .ao = 0.94, .edge = 0.74, .mat_id = hs.MatId.anime_metal, .fam_id = hs.Fam.anime_metal };

            // 1) Crisp Mandarin collar top bronze rim + 4 refined horizontal antique champagne-bronze frog clasps on chest
            const col_rim = [_]mu.RingSpec{
                .{ .center = Vec3.init(-0.003, y_neck + 0.022, 0), .rx = sp.neck_rz * s + 0.021, .rz = sp.neck_rx * s + 0.021, .st = st_acc_trim, .b0 = .neck, .w0 = 0.8, .b1 = .chest },
                .{ .center = Vec3.init(-0.004, y_neck + 0.032, 0), .rx = sp.neck_rz * s + 0.020, .rz = sp.neck_rx * s + 0.020, .st = st_acc_trim, .b0 = .neck, .w0 = 0.8, .b1 = .chest },
            };
            try mu.addLoftedTube(out, &col_rim, segs, false, false);

            for (0..4) |ci| {
                const fc = @as(f32, @floatFromInt(ci)) / 3.0;
                const cy = y_bust + 0.028 - fc * (y_bust - y_under + 0.048);
                const cx = chest_rx * (0.97 - 0.04 * fc);
                const half_z: f32 = 0.056 - 0.007 * fc;
                try mu.addBox(out, Vec3.init(cx, cy, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.007, 0.0055, half_z }, st_acc_trim, .chest);
                try mu.addBox(out, Vec3.init(cx + 0.004, cy, -half_z), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.008, 0.009, 0.009 }, st_acc_trim, .chest);
                try mu.addBox(out, Vec3.init(cx + 0.004, cy, half_z), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.008, 0.009, 0.009 }, st_acc_trim, .chest);
            }
            // Faceted glowing amber diamond brooch pinned at the Mandarin collar throat + sculpted shoulder lapel piping (focuses detail cleanly in upper fifth!)
            const throat_p = Vec3.init(chest_rx * 0.90, y_clav - 0.004, 0);
            try mu.addFacetedGem(out, throat_p, Vec3.init(1, 0.15, 0), Vec3.init(0, 1, 0), 0.026, 0.038, 0.014, st_acc_trim, .chest);
            try mu.addFacetedGem(out, throat_p.add(Vec3.init(0.009, 0, 0)), Vec3.init(1, 0.15, 0), Vec3.init(0, 1, 0), 0.018, 0.028, 0.014, st_accent, .chest);
            for ([2]f32{ -1.0, 1.0 }) |sd| {
                const l0 = Vec3.init(chest_rx * 0.82, y_clav - 0.010, sd * 0.055);
                const l1 = Vec3.init(chest_rx * 0.93, y_under + 0.020, sd * 0.095);
                try mu.addOrientedPrism(out, l0, l1, Vec3.init(1, 0, 0), .{ 0.007, 0.008 }, .{ 0.006, 0.006 }, 4, st_bronze_sec, .chest);
            }
            // Left-cuff amber diamond accent on gauntlet (asymmetric flourish)
            try mu.addFacetedGem(out, wr_l.add(Vec3.init(0.050, 0.045, -0.015)), Vec3.init(0.9, 0, -0.4), Vec3.init(0, 1, 0), 0.014, 0.022, 0.012, st_accent, .fore_l);

            // 2) Dominant LEFT 3-tiered sculptural mountain-ridge champagne-bronze pauldron (`shell_l`, -Z side — bold asymmetric hero silhouette!)
            const p_shl = Vec3.init(sh_l.x, sh_l.y + 0.052, sh_l.z - 0.068);
            // Dark obsidian armored base under-cup
            try mu.addOctPrism(out, p_shl.add(Vec3.init(0, -0.065, 0.018)), p_shl.add(Vec3.init(0, 0.048, -0.036)), .{ 0.145, 0.168 }, .{ 0.106, 0.120 }, 6, st_dark_iron, .shell_l);
            // Three overlapping stepped bronze lames cascading down the upper left arm
            const lames = [_]struct { dy: f32, dz: f32, rx: f32, rz: f32 }{
                .{ .dy = 0.038, .dz = -0.028, .rx = 0.142, .rz = 0.155 },
                .{ .dy = -0.020, .dz = -0.058, .rx = 0.132, .rz = 0.136 },
                .{ .dy = -0.076, .dz = -0.078, .rx = 0.116, .rz = 0.114 },
            };
            for (lames) |lm| {
                const lp = p_shl.add(Vec3.init(0, lm.dy, lm.dz));
                try mu.addOrientedPrism(out, lp.add(Vec3.init(0, -0.026, 0.014)), lp.add(Vec3.init(0, 0.020, -0.022)), Vec3.init(1, 0, 0), .{ lm.rx, lm.rz }, .{ lm.rx * 0.84, lm.rz * 0.82 }, 6, st_bronze_sec, .shell_l);
                try mu.addOrientedPrism(out, lp.add(Vec3.init(0, -0.038, 0.018)), lp.add(Vec3.init(0, -0.024, 0.012)), Vec3.init(1, 0, 0), .{ lm.rx * 0.90, lm.rz * 0.88 }, .{ lm.rx * 0.96, lm.rz * 0.94 }, 6, st_dark_iron, .shell_l);
            }
            // Towering swept mountain-peak bronze blade-crests + small amber boss gem crowning the left pauldron
            try mu.addOrientedPrism(out, p_shl.add(Vec3.init(0.010, 0.044, 0.018)), p_shl.add(Vec3.init(-0.024, 0.225, -0.082)), Vec3.init(1, 0, 0), .{ 0.078, 0.028 }, .{ 0.008, 0.006 }, 4, st_acc_trim, .shell_l);
            try mu.addOrientedPrism(out, p_shl.add(Vec3.init(-0.034, 0.032, -0.018)), p_shl.add(Vec3.init(-0.078, 0.172, -0.125)), Vec3.init(1, 0, 0), .{ 0.058, 0.022 }, .{ 0.006, 0.005 }, 4, st_bronze_sec, .shell_l);
            try mu.addOrientedPrism(out, p_shl.add(Vec3.init(0.052, 0.026, -0.012)), p_shl.add(Vec3.init(0.072, 0.148, -0.112)), Vec3.init(1, 0, 0), .{ 0.048, 0.020 }, .{ 0.006, 0.005 }, 4, st_bronze_sec, .shell_l);
            try mu.addFacetedGem(out, p_shl.add(Vec3.init(0.095, 0.025, -0.055)), Vec3.init(0.82, 0.22, -0.52), Vec3.init(0, 1, 0), 0.020, 0.028, 0.015, st_accent, .shell_l);

            // 3) Sleeker compact RIGHT champagne-bronze pauldron (`shell_r`, +Z side — crisp contrast against towering shell_l)
            const p_shr = Vec3.init(sh_r.x, sh_r.y + 0.028, sh_r.z + 0.022);
            try mu.addOrientedPrism(out, p_shr.add(Vec3.init(0, -0.010, -0.006)), p_shr.add(Vec3.init(0, 0.028, 0.018)), Vec3.init(1, 0, 0), .{ 0.080, 0.082 }, .{ 0.058, 0.060 }, 6, st_bronze_sec, .shell_r);
            try mu.addOrientedPrism(out, p_shr.add(Vec3.init(-0.006, 0.024, 0.002)), p_shr.add(Vec3.init(-0.020, 0.082, 0.038)), Vec3.init(1, 0, 0), .{ 0.034, 0.014 }, .{ 0.005, 0.004 }, 4, st_acc_trim, .shell_r);

            // 4) Six sleek double-beveled diamond floating Mountain-Seal Shields (`shell0..5`):
            // Strong asymmetric crescent: left flank (-Z) fans wider & higher, right flank (+Z) tucks closer behind hip so front mirror overlap <= 65%!
            const shield_specs = [6]struct { ang: f32, r: f32, dy: f32, w: f32, h: f32 }{
                // Left flank (-Z, 3 bold staggered diamonds sweeping wide behind the left pauldron & cloak)
                .{ .ang = -1.48, .r = 0.72, .dy = 0.02, .w = 0.092, .h = 0.210 },
                .{ .ang = -1.92, .r = 0.65, .dy = 0.24, .w = 0.084, .h = 0.188 },
                .{ .ang = -2.24, .r = 0.66, .dy = -0.18, .w = 0.080, .h = 0.172 },
                // Right flank (+Z, 3 sleeker diamonds tucked closer behind back-right flank)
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
            // Sleek chest wrap + asymmetric single left shoulder guard + spirit bamboo stalk slung across back
            try mu.addOctPrism(out, Vec3.init(sh_l.x, sh_l.y, sh_l.z), Vec3.init(sh_l.x, sh_l.y + 0.042, sh_l.z - 0.035), .{ 0.088, 0.085 }, .{ 0.058, 0.055 }, 6, st_armor, .shell_l);
            // Slanted bamboo stalk across back (bound to chest)
            const b0 = Vec3.init(-chest_rx * 1.15, y_waist + 0.04, -0.18);
            const b1 = Vec3.init(-chest_rx * 1.18, y_clav + 0.28, 0.20);
            const bam_st: mu.PartStyle = .{ .col = .{ 0.16, 0.24, 0.18 }, .rough = 0.65, .ao = 0.9, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
            try mu.addOctPrism(out, b0, b1, .{ 0.022, 0.022 }, .{ 0.018, 0.018 }, 6, bam_st, .chest);
            try mu.addBox(out, b1, Vec3.init(-1, 0, 0), Vec3.init(0, 1, 0), .{ 0.010, 0.045, 0.022 }, st_accent, .chest);
        },
        .warlord_aatrox => {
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

    if (outfit == .heavy_warden) {
        // Tailored matte-black sleeve + dark leather/obsidian gauntlet (low env reflection so it stays deep black, not grey!)
        const cuff_p = el.add(wr.sub(el).mul(0.32));
        const st_glove: mu.PartStyle = .{ .col = mu.mix3(st_pri.col, st_metal.col, 0.25), .metal = 0.14, .rough = 0.58, .ao = 0.88, .edge = 0.56, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
        const sleeve_rings = [_]mu.RingSpec{
            .{ .center = sh.add(Vec3.init(0, 0.02, 0)), .rx = r_sh, .rz = r_sh, .st = st_pri, .b0 = b_arm },
            .{ .center = el.add(Vec3.init(0, 0.02, 0)), .rx = r_el, .rz = r_el, .st = st_pri, .b0 = b_arm, .w0 = 0.5, .b1 = b_fore },
            .{ .center = cuff_p, .rx = r_el * 0.86, .rz = r_el * 0.86, .st = st_pri, .b0 = b_fore },
        };
        try mu.addLoftedTube(out, &sleeve_rings, segs, false, false);
        const bracer_rings = [_]mu.RingSpec{
            .{ .center = cuff_p, .rx = r_el * 0.94, .rz = r_el * 0.94, .st = st_glove, .b0 = b_fore },
            .{ .center = wr.add(Vec3.init(0, 0.005, 0)), .rx = r_wr, .rz = r_wr, .st = st_glove, .b0 = b_fore, .w0 = 0.88, .b1 = b_arm },
        };
        try mu.addLoftedTube(out, &bracer_rings, segs, false, false);
        // Separate narrow bronze cuff band right at the top lip of the gauntlet
        const trim_acc = mu.PartStyle{ .col = st_trim.col, .metal = 0.86, .rough = 0.28, .ao = 0.95, .edge = 0.72, .mat_id = hs.MatId.anime_accent, .fam_id = hs.Fam.anime_metal };
        const cuff_band = [_]mu.RingSpec{
            .{ .center = cuff_p.add(wr.sub(el).mul(-0.04)), .rx = r_el * 0.97, .rz = r_el * 0.97, .st = trim_acc, .b0 = b_fore },
            .{ .center = cuff_p.add(wr.sub(el).mul(0.06)), .rx = r_el * 0.99, .rz = r_el * 0.99, .st = trim_acc, .b0 = b_fore },
        };
        try mu.addLoftedTube(out, &cuff_band, segs, false, false);
        return;
    }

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

    if (outfit == .heavy_warden) {
        // V3 sleek tailored matte-black trousers + sculpted obsidian armored knee-boots (ZERO smeared yellow shin blob!)
        const trouser_rings = [_]mu.RingSpec{
            .{ .center = kn.add(Vec3.init(0, -0.02, 0)), .rx = r_kn * 0.96, .rz = r_kn * 0.96, .st = st_drk, .b0 = b_shin, .w0 = 0.4, .b1 = b_thigh },
            .{ .center = hp.add(Vec3.init(0, -0.02, 0)), .rx = r_th, .rz = r_th, .st = st_drk, .b0 = b_thigh },
        };
        try mu.addLoftedTube(out, &trouser_rings, segs, false, false);

        const st_boot: mu.PartStyle = .{ .col = mu.mix3(st_drk.col, st_metal.col, 0.30), .metal = 0.16, .rough = 0.56, .ao = 0.88, .edge = 0.56, .mat_id = hs.MatId.anime_cloth, .fam_id = hs.Fam.anime_cloth };
        const boot_rings = [_]mu.RingSpec{
            .{ .center = ak, .rx = r_ak * 1.06, .rz = r_ak * 1.04, .st = st_boot, .b0 = b_shin, .w0 = 0.85, .b1 = b_foot },
            .{ .center = ak.add(kn.sub(ak).mul(0.58)), .rx = r_ca * 1.06, .rz = r_ca * 1.04, .st = st_boot, .b0 = b_shin },
            .{ .center = kn.add(Vec3.init(0.008, 0.015, 0)), .rx = r_kn * 1.08, .rz = r_kn * 1.04, .st = st_boot, .b0 = b_shin, .w0 = 0.72, .b1 = b_thigh },
        };
        try mu.addLoftedTube(out, &boot_rings, segs, false, false);
        // Sharp sculpted front knee-cop crest on the high-boot (matching warden_v3_concept, kept matte dark for clean legs)
        try mu.addOrientedPrism(out, kn.add(Vec3.init(r_kn * 0.86, -0.07, 0)), kn.add(Vec3.init(r_kn * 1.02, 0.075, 0)), Vec3.init(1, 0, 0), .{ 0.018, 0.044 }, .{ 0.008, 0.014 }, 4, st_boot, b_shin);
        // Contoured dark armored boot foot with tapered toe
        const foot_b = Vec3.init(ak.x + 0.025, ak.y * 0.42, ak.z);
        const foot_t = Vec3.init(ak.x + sp.foot_len * s * 0.88, ak.y * 0.28, ak.z);
        try mu.addOrientedPrism(out, foot_b, foot_t, Vec3.init(0, 1, 0), .{ ak.y * 0.46, r_ak * 1.08 }, .{ ak.y * 0.22, r_ak * 0.72 }, 6, st_boot, b_foot);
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
        // 重甲 (Warden V3): sleek tailored V-split matte-obsidian coat flaps hugging upper thighs so long dark boots read cleanly!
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
        // 玄: knee-length lamellar bell, the heaviest hem on the field.
        .overlord_mordekaiser => &.{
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
        // 长袍: long hems, each with its own outline.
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
        // 兽皮: ragged strips of uneven length.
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
    st_pri: mu.PartStyle,
    st_team: mu.PartStyle,
    st_trim: mu.PartStyle,
) !void {
    if (outfit == .heavy_warden) {
        // V3 asymmetric grand sweeping two-sided obsidian mantle:
        // Matte velvet-black outside with deep team-dyed hem & left shoulder cowl + vivid imperial cobalt-sapphire team lining inside!
        // Asymmetrically biased to the LEFT (-Z) under the towering mountain pauldron so front mirror overlap drops <= 65% and top-down team % hits 7-10%.
        const st_team_hem: mu.PartStyle = .{ .col = st_pri.col, .rough = 0.58, .ao = 0.94, .mat_id = hs.MatId.anime_cloth_team, .fam_id = hs.Fam.anime_cloth, .team_frac = 0.86 };
        const steps = 5;
        var main_nodes: [steps]mu.TwoFaceNode = undefined;
        const len_main: f32 = 1.16;
        for (0..steps) |i| {
            const f = @as(f32, @floatFromInt(i)) / @as(f32, steps - 1);
            const drop = f * len_main;
            const back = -chest_rx - 0.045 - 0.29 * f - 0.04 * @sin(f * std.math.pi);
            const w = 0.19 + 0.19 * f;
            const z_bias = -0.07 - 0.14 * f; // sweeps asymmetrically toward LEFT (-Z)
            const b: GameBone = @enumFromInt(@intFromEnum(GameBone.cape0) + i);
            const b_prev: GameBone = if (i == 0) .chest else @enumFromInt(@intFromEnum(GameBone.cape0) + i - 1);
            // Keep center-back stately obsidian with a subtle cobalt hem fade; side wings carry the top-down team band (hits ~8% team, ~64% base).
            const outer_st = if (i == steps - 1) st_team_hem else st_pri;
            main_nodes[i] = .{
                .p = Vec3.init(back, y_clav + 0.015 - drop, z_bias),
                .right = Vec3.init(0, 0, 1),
                .half_w = w,
                .thick = 0.014,
                .st_front = outer_st,
                .st_back = st_team,
                .st_edge = st_team_hem,
                .b0 = b,
                .w0 = if (i == 0) 0.72 else 0.80,
                .b1 = b_prev,
                .arch = 0.05 * f,
            };
        }
        try mu.addTwoFaceRibbon(out, &main_nodes);

        // Sweeping LEFT side-wing (-Z): broad & dramatic with open vivid cobalt-sapphire lining clearly visible from front & top-down!
        {
            var wnodes: [steps]mu.TwoFaceNode = undefined;
            const len_l: f32 = 1.28;
            for (0..steps) |i| {
                const f = @as(f32, @floatFromInt(i)) / @as(f32, steps - 1);
                const drop = f * len_l;
                const back = -chest_rx - 0.01 - 0.15 * f;
                const z_pos = -(chest_rz * 0.96 + 0.29 * f + 0.10 * f * f);
                const w = 0.110 + 0.145 * f * (1.0 - 0.16 * f * f);
                const b: GameBone = @enumFromInt(@intFromEnum(GameBone.cape0) + i);
                const b_prev: GameBone = if (i == 0) .chest else @enumFromInt(@intFromEnum(GameBone.cape0) + i - 1);
                const r_dir = Vec3.init(-(0.58 + 0.12 * f), 0, 0.80).norm();
                wnodes[i] = .{
                    .p = Vec3.init(back, y_clav + 0.010 - drop, z_pos),
                    .right = r_dir,
                    .half_w = w,
                    .thick = 0.012,
                    .st_front = if (i == 0 or i >= steps - 2) st_team_hem else st_pri,
                    .st_back = st_team,
                    .st_edge = st_team,
                    .b0 = b,
                    .w0 = if (i == 0) 0.72 else 0.80,
                    .b1 = b_prev,
                    .arch = 0.03 * f,
                };
            }
            try mu.addTwoFaceRibbon(out, &wnodes);
        }

        // Compact RIGHT side-tail (+Z): tucked sleeker & shorter to keep strong asymmetry & clear space for warhammer!
        {
            var wnodes: [steps]mu.TwoFaceNode = undefined;
            const len_r: f32 = 0.88;
            for (0..steps) |i| {
                const f = @as(f32, @floatFromInt(i)) / @as(f32, steps - 1);
                const drop = f * len_r;
                const back = -chest_rx - 0.03 - 0.12 * f;
                const z_pos = chest_rz * 0.78 + 0.06 * f;
                const w = 0.062 + 0.045 * f * (1.0 - 0.25 * f * f);
                const b: GameBone = @enumFromInt(@intFromEnum(GameBone.cape0) + i);
                const b_prev: GameBone = if (i == 0) .chest else @enumFromInt(@intFromEnum(GameBone.cape0) + i - 1);
                const r_dir = Vec3.init(0.45, 0, 0.89).norm();
                wnodes[i] = .{
                    .p = Vec3.init(back, y_clav - 0.005 - drop, z_pos),
                    .right = r_dir,
                    .half_w = w,
                    .thick = 0.011,
                    .st_front = if (i >= steps - 2) st_team_hem else st_pri,
                    .st_back = st_team,
                    .st_edge = st_pri,
                    .b0 = b,
                    .w0 = if (i == 0) 0.72 else 0.80,
                    .b1 = b_prev,
                    .arch = 0.018 * f,
                };
            }
            try mu.addTwoFaceRibbon(out, &wnodes);
        }
        return;
    }

    const CapeCfg = struct { w0: f32, w1: f32, len: f32, z_off: f32 };
    const cfg: CapeCfg = switch (outfit) {
        // 重甲: broad capes.
        .heavy_warden => .{ .w0 = 0.16, .w1 = 0.24, .len = 0.86, .z_off = -0.08 },
        .heavy_darius => .{ .w0 = 0.17, .w1 = 0.26, .len = 0.78, .z_off = -0.10 },
        .overlord_mordekaiser => .{ .w0 = 0.18, .w1 = 0.28, .len = 0.98, .z_off = -0.06 },
        // 短打: long narrow sashes off one shoulder; 魁 a short shoulder mantle.
        .agile_ash => .{ .w0 = 0.05, .w1 = 0.07, .len = 1.05, .z_off = 0.12 },
        .agile_riven => .{ .w0 = 0.05, .w1 = 0.065, .len = 0.95, .z_off = -0.12 },
        .wire_camille => .{ .w0 = 0.045, .w1 = 0.06, .len = 1.12, .z_off = 0.10 },
        .sett_coat => .{ .w0 = 0.20, .w1 = 0.25, .len = 0.34, .z_off = -0.10 },
        // 长袍: 炽 a long cape, 甄 a capelet, 翎 a silk streamer.
        .warlord_aatrox => .{ .w0 = 0.15, .w1 = 0.22, .len = 1.05, .z_off = -0.09 },
        .duelist_fiora => .{ .w0 = 0.12, .w1 = 0.15, .len = 0.40, .z_off = 0.08 },
        .dancer_irelia => .{ .w0 = 0.06, .w1 = 0.09, .len = 1.15, .z_off = 0.00 },
        // 兽皮: short fur mantle.
        .beast_volibear => .{ .w0 = 0.15, .w1 = 0.24, .len = 0.56, .z_off = -0.09 },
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
}
