const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;
const GameBone = hs.GameBone;
const v3 = mu.v3;

fn slot(s: u8, mul: f32, metal: f32, rough: f32, edge: f32, team: f32, em: f32) mu.PartStyle {
    return mu.modSlot(s, mul, metal, rough, edge, em, team, false);
}

const T = enum(u3) { pri, sec, drk, metal, trim, accent, acc_robe, team };
const SkirtRef = enum { hip, calf, knee, ankle };
const PauldronMode = enum { none, light_after, heavy_after, light_before };
const lr_sides = [2]struct { side: f32, arm: GameBone, fore: GameBone, thigh: GameBone, shin: GameBone, foot: GameBone }{
    .{ .side = -1.0, .arm = .arm_l, .fore = .fore_l, .thigh = .thigh_l, .shin = .shin_l, .foot = .foot_l },
    .{ .side = 1.0, .arm = .arm_r, .fore = .fore_r, .thigh = .thigh_r, .shin = .shin_r, .foot = .foot_r },
};

fn bodyStyles() [8]mu.PartStyle {
    return .{
        slot(4, 1.0, 0.0, 0.62, 0.50, 0.0, 0.0),  slot(5, 1.0, 0.0, 0.65, 0.48, 0.0, 0.0),  slot(6, 1.0, 0.0, 0.70, 0.44, 0.0, 0.0),  slot(7, 1.0, 0.78, 0.32, 0.64, 0.0, 0.0),
        slot(8, 1.0, 0.88, 0.26, 0.72, 0.0, 0.0), slot(9, 1.0, 0.0, 0.34, 0.60, 0.0, 0.22), slot(9, 1.0, 0.0, 0.42, 0.58, 0.0, 0.14), slot(4, 1.0, 0.0, 0.58, 0.52, 0.24, 0.0),
    };
}

fn addCollarAndBelt(out: *BakeMesh, sp: spec.CharSpec, s: f32, st: [8]mu.PartStyle, segs: usize, collar_h: f32, belt_w: f32) !void {
    const sec = st[@backingInt(T.sec)];
    const team = st[@backingInt(T.team)];
    const trim = st[@backingInt(T.trim)];
    try mu.addLoftedTube(out, &.{
        .{ .center = v3(0.002, sp.y_clavicle * s - 0.008, 0), .rx = sp.neck_rz * s + 0.020, .rz = sp.neck_rx * s + 0.020, .st = sec, .b0 = .chest, .w0 = 0.7, .b1 = .neck },
        .{ .center = v3(-0.004, sp.y_neck_base * s + collar_h, 0), .rx = sp.neck_rz * s + 0.017, .rz = sp.neck_rx * s + 0.017, .st = sec, .b0 = .neck, .w0 = 0.8, .b1 = .chest },
    }, segs, false, true);

    const y_waist = sp.y_waist * s;
    const wx = sp.waist_rz * s + 0.032;
    const wz = sp.waist_rx * s + 0.032;
    try mu.addLoftedTube(out, &.{
        .{ .center = v3(0.004, y_waist - belt_w * 0.5, 0), .rx = wx * 1.04, .rz = wz * 1.04, .st = team, .b0 = .spine, .w0 = 0.75, .b1 = .hips },
        .{ .center = v3(0.006, y_waist + belt_w * 0.5, 0), .rx = wx * 1.04, .rz = wz * 1.04, .st = team, .b0 = .spine, .w0 = 0.65, .b1 = .chest },
    }, segs, false, true);
    try mu.addLoftedTube(out, &.{
        .{ .center = v3(0.005, y_waist + belt_w * 0.36, 0), .rx = wx * 1.06, .rz = wz * 1.06, .st = trim, .b0 = .spine, .w0 = 0.65, .b1 = .chest },
        .{ .center = v3(0.005, y_waist + belt_w * 0.62, 0), .rx = wx * 1.05, .rz = wz * 1.05, .st = trim, .b0 = .spine, .w0 = 0.65, .b1 = .chest },
    }, segs, false, true);

    const buckle = v3(wx + 0.010, y_waist, 0.024);
    try mu.addCylinderLimb(out, buckle.add(v3(0, -0.024, -0.020)), buckle.add(v3(0, 0.024, -0.020)), .{ 0.014, 0.024 }, .{ 0.014, 0.024 }, 6, trim, .spine);
    try mu.addCylinderLimb(out, buckle.add(v3(0.007, -0.014, -0.020)), buckle.add(v3(0.007, 0.014, -0.020)), .{ 0.010, 0.013 }, .{ 0.010, 0.013 }, 6, st[@backingInt(T.accent)], .spine);
}

fn addBoots(out: *BakeMesh, sp: spec.CharSpec, s: f32, st_boot: mu.PartStyle, st_cuff: mu.PartStyle, segs: usize, high_cut: bool) !void {
    for (lr_sides) |sd| {
        const z = sd.side * sp.hip_x * s * 0.90;
        const y_top = if (high_cut) (sp.y_knee + (sp.y_crotch - sp.y_knee) * (if (sd.side > 0) @as(f32, 0.44) else 0.34)) * s else (sp.y_knee + 0.02) * s;
        const r_knee = sp.knee_r * s + 0.009;
        const r_top = if (high_cut) sp.thigh_rx * s + 0.010 else r_knee + 0.004;
        const top_b = if (high_cut) sd.thigh else sd.shin;
        try mu.addLoftedTube(out, &.{
            .{ .center = v3(0.0, sp.y_ankle * s, z), .rx = @max(sp.ankle_rx, sp.ankle_rz) * s + 0.008, .rz = @max(sp.ankle_rx, sp.ankle_rz) * s + 0.008, .st = st_boot, .b0 = sd.foot, .w0 = 0.65, .b1 = sd.shin },
            .{ .center = v3(-0.004, sp.y_calf_peak * s, z), .rx = @max(sp.calf_rx, sp.calf_rz) * s + 0.009, .rz = @max(sp.calf_rx, sp.calf_rz) * s + 0.009, .st = st_boot, .b0 = sd.shin },
            .{ .center = v3(0.005, sp.y_knee * s, z), .rx = r_knee, .rz = r_knee, .st = st_boot, .b0 = sd.shin, .w0 = 0.75, .b1 = sd.thigh },
            .{ .center = v3(0.0, y_top, z), .rx = r_top, .rz = r_top, .st = st_boot, .b0 = top_b },
        }, segs, false, true);
        try mu.addLoftedTube(out, &.{
            .{ .center = v3(0, y_top - 0.022, z), .rx = r_top + 0.005, .rz = r_top + 0.005, .st = st_cuff, .b0 = top_b },
            .{ .center = v3(0, y_top + 0.010, z), .rx = r_top + 0.006, .rz = r_top + 0.006, .st = st_cuff, .b0 = top_b },
        }, segs, false, true);
        const f_len = sp.foot_len * s;
        try mu.addLoftedTube(out, &.{
            .{ .center = v3(-0.032, 0.010, z), .rx = 0.042 * s, .rz = 0.046 * s, .st = st_boot, .b0 = sd.foot },
            .{ .center = v3(f_len * 0.42, 0.010, z), .rx = 0.044 * s, .rz = 0.044 * s, .st = st_boot, .b0 = sd.foot },
            .{ .center = v3(f_len * 0.92, 0.020, z), .rx = 0.024 * s, .rz = 0.030 * s, .st = st_boot, .b0 = sd.foot },
        }, segs, true, true);
    }
}

fn addAsymPauldrons(out: *BakeMesh, sp: spec.CharSpec, s: f32, st: [8]mu.PartStyle, segs: usize, heavy: bool) !void {
    const y_sh = sp.y_shoulder * s;
    const z_sh = sp.shoulder_x * s;
    const sc: f32 = if (heavy) 1.32 else 0.90;
    const met = st[@backingInt(T.metal)];
    try mu.addLoftedTube(out, &.{
        .{ .center = v3(0, y_sh + 0.070 * sc, -z_sh - 0.02 * sc), .rx = 0.062 * sc, .rz = 0.042 * sc, .st = met, .b0 = .chest, .w0 = 0.55, .b1 = .arm_l },
        .{ .center = v3(0, y_sh + 0.014 * sc, -z_sh - 0.072 * sc), .rx = 0.090 * sc, .rz = 0.066 * sc, .st = met, .b0 = .arm_l, .w0 = 0.65, .b1 = .chest },
        .{ .center = v3(0, y_sh - 0.060 * sc, -z_sh - 0.105 * sc), .rx = 0.078 * sc, .rz = 0.052 * sc, .st = met, .b0 = .arm_l, .w0 = 0.85, .b1 = .chest },
    }, segs, true, false);
    try mu.addLoftedTube(out, &.{
        .{ .center = v3(0, y_sh + 0.056 * sc, -z_sh - 0.03 * sc), .rx = 0.070 * sc, .rz = 0.048 * sc, .st = st[@backingInt(T.trim)], .b0 = .arm_l, .w0 = 0.6, .b1 = .chest },
        .{ .center = v3(0, y_sh + 0.036 * sc, -z_sh - 0.05 * sc), .rx = 0.084 * sc, .rz = 0.060 * sc, .st = st[@backingInt(T.trim)], .b0 = .arm_l, .w0 = 0.6, .b1 = .chest },
    }, segs, false, true);
    const r_sc = sc * 0.68;
    try mu.addLoftedTube(out, &.{
        .{ .center = v3(0, y_sh + 0.052 * r_sc, z_sh + 0.018 * r_sc), .rx = 0.054 * r_sc, .rz = 0.038 * r_sc, .st = met, .b0 = .chest, .w0 = 0.5, .b1 = .arm_r },
        .{ .center = v3(0, y_sh - 0.032 * r_sc, z_sh + 0.072 * r_sc), .rx = 0.070 * r_sc, .rz = 0.048 * r_sc, .st = met, .b0 = .arm_r, .w0 = 0.75, .b1 = .chest },
    }, segs, true, false);
}

fn addBracers(out: *BakeMesh, sp: spec.CharSpec, s: f32, st_main: mu.PartStyle, st_trim: mu.PartStyle, segs: usize, both_sleeves: bool) !void {
    for (lr_sides) |sd| {
        const z = sd.side * sp.shoulder_x * s;
        const y_el = (sp.y_shoulder - sp.upper_arm_len) * s;
        const y_wr = (sp.y_shoulder - sp.upper_arm_len - sp.forearm_len) * s;
        const r_w = 0.031 * s;
        if (both_sleeves) {
            try mu.addLoftedTube(out, &.{
                .{ .center = v3(0, sp.y_shoulder * s, z), .rx = 0.040 * s + 0.008, .rz = 0.040 * s + 0.008, .st = st_main, .b0 = sd.arm, .w0 = 0.75, .b1 = .chest },
                .{ .center = v3(0, y_el + 0.01, z), .rx = r_w + 0.010, .rz = r_w + 0.010, .st = st_main, .b0 = sd.fore, .w0 = 0.65, .b1 = sd.arm },
                .{ .center = v3(0, y_wr + 0.03, z), .rx = r_w + 0.012, .rz = r_w + 0.012, .st = st_main, .b0 = sd.fore },
            }, segs, false, true);
        }
        try mu.addLoftedTube(out, &.{
            .{ .center = v3(0, y_el * 0.35 + y_wr * 0.65, z), .rx = r_w + 0.013, .rz = r_w + 0.013, .st = st_trim, .b0 = sd.fore },
            .{ .center = v3(0, y_wr + 0.016, z), .rx = r_w + 0.011, .rz = r_w + 0.011, .st = st_trim, .b0 = sd.fore },
        }, segs, false, true);
    }
}

fn addFrontBackTabs(out: *BakeMesh, sp: spec.CharSpec, s: f32, st: [8]mu.PartStyle, len_f: f32, len_b: f32, w: f32) !void {
    const drk = st[@backingInt(T.drk)];
    const trm = st[@backingInt(T.trim)];
    for ([2]struct { dir_x: f32, l: f32, w0: f32, w1: f32, bone: GameBone, part: mu.PartStyle }{
        .{ .dir_x = 1.0, .l = len_f, .w0 = w * 0.75, .w1 = w * 0.42, .bone = .skirt_f, .part = st[@backingInt(T.sec)] },
        .{ .dir_x = -1.0, .l = len_b, .w0 = w * 1.15, .w1 = w * 0.85, .bone = .skirt_b, .part = st[@backingInt(T.pri)] },
    }) |p| {
        if (p.l <= 0.02) continue;
        const right = v3(0, 0, p.dir_x);
        const out_n = v3(p.dir_x, 0, 0);
        const top = v3(p.dir_x * (sp.hip_rz_back * s + 0.028), sp.y_waist * s - 0.01, 0);
        try mu.addTwoSidedRibbon(out, &.{
            .{ .p = top, .right = right, .half_w = p.w0, .thick = 0.010, .st_front = p.part, .st_back = drk, .st_edge = trm, .b0 = p.bone, .w0 = 0.7, .b1 = .hips, .arch = 0.014 },
            .{ .p = top.add(out_n.mul(0.032)).add(v3(0, -p.l * 0.5, 0)), .right = right, .half_w = (p.w0 + p.w1) * 0.5, .thick = 0.009, .st_front = p.part, .st_back = drk, .st_edge = trm, .b0 = p.bone, .arch = 0.018 },
            .{ .p = top.add(out_n.mul(0.056)).add(v3(0, -p.l, 0)), .right = right, .half_w = p.w1, .thick = 0.008, .st_front = p.part, .st_back = drk, .st_edge = trm, .b0 = p.bone, .arch = 0.012 },
        });
    }
}

fn addLoftedSkirt(out: *BakeMesh, sp: spec.CharSpec, s: f32, st_main: mu.PartStyle, st_hem: mu.PartStyle, segs: usize, y_bot: f32, flare: f32) !void {
    const y_h = sp.y_hip_wide * s;
    const hx = @max(sp.hip_rz_front, sp.hip_rz_back) * s + 0.028;
    const hz = sp.hip_rx * s + 0.028;
    try mu.addLoftedTube(out, &.{
        .{ .center = v3(0, y_bot, 0), .rx = hx * flare, .rz = hz * flare, .st = st_main, .b0 = .skirt_b, .w0 = 0.55, .b1 = .hips },
        .{ .center = v3(0, (y_bot + y_h) * 0.5, 0), .rx = hx * (1.0 + (flare - 1.0) * 0.5), .rz = hz * (1.0 + (flare - 1.0) * 0.5), .st = st_main, .b0 = .hips, .w0 = 0.75, .b1 = .skirt_b },
        .{ .center = v3(0.002, y_h, 0), .rx = hx * 1.04, .rz = hz * 1.04, .st = st_main, .b0 = .hips },
        .{ .center = v3(0.005, sp.y_waist * s, 0), .rx = sp.waist_rz * s + 0.026, .rz = sp.waist_rx * s + 0.026, .st = st_main, .b0 = .spine },
    }, segs, false, false);
    try mu.addLoftedTube(out, &.{
        .{ .center = v3(0, y_bot, 0), .rx = hx * flare + 0.006, .rz = hz * flare + 0.006, .st = st_hem, .b0 = .skirt_b, .w0 = 0.55, .b1 = .hips },
        .{ .center = v3(0, y_bot + 0.045, 0), .rx = hx * (flare * 0.97) + 0.006, .rz = hz * (flare * 0.97) + 0.006, .st = st_hem, .b0 = .skirt_b, .w0 = 0.55, .b1 = .hips },
    }, segs, false, true);
}

const SkirtCfg = struct { ref: SkirtRef, dy: f32 = 0, flare: f32, acc: bool = false };
const ArchWear = struct {
    arch: hs.BodyArchetype,
    bodice_metal: bool = false,
    hip_dy: f32 = 0,
    hip_k: f32 = 1.02,
    hip_w0: f32 = 0.8,
    has_under: bool = false,
    beast_torso: bool = false,
    slim_top: bool = false,
    waist_x: f32 = 0.008,
    waist_k: f32 = 1.0,
    bust_x: f32 = 0.004,
    bust_rxk: f32 = 1.0,
    bust_rzk: f32 = 1.0,
    clav_x: f32 = -0.006,
    clav_k: f32 = 0.86,
    chest_gem: bool = false,
    strap: bool = false,
    skirt: ?SkirtCfg = null,
    tabs: ?[3]f32 = null,
    collar_h: f32,
    belt_w: f32,
    pauldron: PauldronMode = .none,
    bracer_st: T = .pri,
    both_sleeves: bool = false,
    boot: ?struct { metal_body: bool, trim_cuff: bool, high_cut: bool } = null,
};

const arch_wears = [_]ArchWear{
    .{ .arch = .body_female_slim, .hip_dy = 0.03, .hip_k = 0.98, .has_under = true, .slim_top = true, .bust_x = 0.002, .clav_x = -0.004, .clav_k = 0.78, .skirt = .{ .ref = .hip, .dy = -0.14, .flare = 1.18 }, .tabs = .{ 0.20, 0.30, 0.08 }, .collar_h = 0.014, .belt_w = 0.054, .boot = .{ .metal_body = false, .trim_cuff = true, .high_cut = true } },
    .{ .arch = .body_female_robe, .clav_x = -0.004, .clav_k = 0.82, .skirt = .{ .ref = .calf, .dy = 0.06, .flare = 1.48 }, .tabs = .{ 0.42, 0.50, 0.095 }, .collar_h = 0.024, .belt_w = 0.068, .bracer_st = .sec, .boot = .{ .metal_body = false, .trim_cuff = true, .high_cut = false } },
    .{ .arch = .body_female_armor, .bodice_metal = true, .waist_k = 1.03, .bust_x = 0.006, .bust_rxk = 1.06, .bust_rzk = 1.05, .clav_k = 0.88, .skirt = .{ .ref = .hip, .dy = -0.16, .flare = 1.24 }, .tabs = .{ 0.28, 0.36, 0.085 }, .collar_h = 0.020, .belt_w = 0.064, .pauldron = .light_after, .bracer_st = .metal, .boot = .{ .metal_body = true, .trim_cuff = true, .high_cut = true } },
    .{ .arch = .body_male_agile, .hip_dy = -0.04, .waist_k = 1.03, .bust_rxk = 1.03, .bust_rzk = 1.03, .clav_k = 0.85, .tabs = .{ 0.22, 0.28, 0.075 }, .collar_h = 0.022, .belt_w = 0.064, .pauldron = .light_after, .bracer_st = .metal, .boot = .{ .metal_body = false, .trim_cuff = true, .high_cut = false } },
    .{ .arch = .body_male_robe, .hip_k = 1.05, .waist_k = 1.04, .bust_rxk = 1.04, .bust_rzk = 1.04, .skirt = .{ .ref = .knee, .flare = 1.32 }, .tabs = .{ 0.36, 0.46, 0.090 }, .collar_h = 0.042, .belt_w = 0.076, .both_sleeves = true, .boot = .{ .metal_body = false, .trim_cuff = true, .high_cut = false } },
    .{ .arch = .body_male_heavy, .bodice_metal = true, .hip_k = 1.08, .waist_x = 0.010, .waist_k = 1.08, .bust_x = 0.008, .bust_rxk = 1.14, .bust_rzk = 1.12, .clav_k = 0.94, .chest_gem = true, .tabs = .{ 0.28, 0.34, 0.105 }, .collar_h = 0.030, .belt_w = 0.084, .pauldron = .heavy_after, .bracer_st = .metal, .both_sleeves = true, .boot = .{ .metal_body = true, .trim_cuff = true, .high_cut = false } },
    .{ .arch = .body_yordle, .hip_dy = -0.03, .hip_k = 1.12, .waist_k = 1.10, .bust_rxk = 1.08, .bust_rzk = 1.08, .clav_x = -0.004, .clav_k = 0.88, .collar_h = 0.018, .belt_w = 0.072, .both_sleeves = true, .boot = .{ .metal_body = false, .trim_cuff = true, .high_cut = false } },
    .{ .arch = .body_beast, .hip_k = 1.06, .waist_x = 0.010, .waist_k = 1.06, .beast_torso = true, .strap = true, .tabs = .{ 0.28, 0.34, 0.11 }, .collar_h = 0.012, .belt_w = 0.088, .pauldron = .light_before, .bracer_st = .metal, .boot = .{ .metal_body = false, .trim_cuff = false, .high_cut = false } },
    .{ .arch = .body_floating, .hip_w0 = 1.0, .waist_x = 0.006, .waist_k = 1.02, .bust_rxk = 1.02, .bust_rzk = 1.02, .clav_k = 0.84, .skirt = .{ .ref = .ankle, .dy = 0.10, .flare = 1.50, .acc = true }, .tabs = .{ 0.44, 0.56, 0.095 }, .collar_h = 0.044, .belt_w = 0.064, .both_sleeves = true },
};

pub fn buildArchetypeOutfit(out: *BakeMesh, arch: hs.BodyArchetype, sp: spec.CharSpec, hr: hs.HangRig, lod_level: u8) !void {
    const w = arch_wears[@backingInt(arch)];
    std.debug.assert(w.arch == arch);
    const st = bodyStyles();
    const s = hr.scale;
    const segs: usize = if (lod_level == 0) 14 else 10;
    const limb_segs: usize = if (lod_level == 0) 10 else 8;

    const chest_rx = sp.chest_rz * s + 0.026;
    const chest_rz = sp.chest_rx * s + 0.024;
    const waist_rx = sp.waist_rz * s + 0.020;
    const waist_rz = sp.waist_rx * s + 0.020;
    const hip_rx = @max(sp.hip_rz_front, sp.hip_rz_back) * s + 0.024;
    const hip_rz = sp.hip_rx * s + 0.024;
    const b_st = st[@backingInt(if (w.bodice_metal) T.metal else .pri)];

    var rings: [5]mu.RingSpec = undefined;
    rings[0] = .{ .center = v3(0, sp.y_hip_wide * s + w.hip_dy, 0), .rx = hip_rx * w.hip_k, .rz = hip_rz * w.hip_k, .st = b_st, .b0 = .hips, .w0 = w.hip_w0, .b1 = .spine };
    rings[1] = .{ .center = v3(w.waist_x, sp.y_waist * s, 0), .rx = waist_rx * w.waist_k, .rz = waist_rz * w.waist_k, .st = b_st, .b0 = .spine, .w0 = 0.7, .b1 = .chest };
    var n_rings: usize = 2;
    if (w.beast_torso) {
        rings[2] = .{ .center = v3(0.010, sp.y_underbust * s, 0), .rx = chest_rx * 1.02, .rz = chest_rz * 1.02, .st = b_st, .b0 = .chest };
        n_rings = 3;
    } else {
        if (w.has_under) {
            rings[n_rings] = .{ .center = v3(0.006, sp.y_underbust * s, 0), .rx = chest_rx * 0.95, .rz = chest_rz * 0.95, .st = b_st, .b0 = .chest, .w0 = 0.85, .b1 = .spine };
            n_rings += 1;
        }
        rings[n_rings] = .{ .center = v3(w.bust_x, sp.y_bust * s, 0), .rx = chest_rx * w.bust_rxk, .rz = chest_rz * w.bust_rzk, .st = b_st, .b0 = .chest };
        rings[n_rings + 1] = .{ .center = v3(w.clav_x, sp.y_clavicle * s - (if (w.slim_top) @as(f32, 0.02) else 0.0), 0), .rx = chest_rx * w.clav_k, .rz = chest_rz * (if (w.slim_top) @as(f32, 0.80) else w.clav_k), .st = b_st, .b0 = .chest, .w0 = if (w.slim_top) 1.0 else 0.85, .b1 = if (w.slim_top) .chest else .neck };
        n_rings += 2;
    }
    try mu.addLoftedTube(out, rings[0..n_rings], segs, false, true);

    if (w.chest_gem) try mu.addCylinderLimb(out, v3(chest_rx * 1.14, sp.y_bust * s - 0.02, -0.02), v3(chest_rx * 1.14, sp.y_bust * s + 0.04, -0.02), .{ 0.022, 0.022 }, .{ 0.018, 0.018 }, 6, st[@backingInt(T.accent)], .chest);
    if (w.strap) try mu.addCylinderLimb(out, v3(0.02, sp.y_hip_wide * s + 0.08, -chest_rz * 0.82), v3(0.02, sp.y_clavicle * s + 0.02, chest_rz * 0.82), .{ 0.036, 0.036 }, .{ 0.036, 0.036 }, 6, st[@backingInt(T.trim)], .chest);

    if (w.skirt) |sk| {
        const y_ref = ([4]f32{ sp.y_hip_wide, sp.y_calf_peak, sp.y_knee, sp.y_ankle })[@backingInt(sk.ref)];
        try addLoftedSkirt(out, sp, s, st[@backingInt(T.pri)], st[@backingInt(if (sk.acc) T.acc_robe else .trim)], segs, (y_ref + sk.dy) * s, sk.flare);
    }
    if (w.pauldron == .light_before) try addAsymPauldrons(out, sp, s, st, limb_segs, false);
    if (w.tabs) |tb| try addFrontBackTabs(out, sp, s, st, tb[0] * s, tb[1] * s, tb[2] * s);
    try addCollarAndBelt(out, sp, s, st, segs, w.collar_h, w.belt_w);
    if (w.pauldron == .light_after or w.pauldron == .heavy_after) try addAsymPauldrons(out, sp, s, st, limb_segs, w.pauldron == .heavy_after);
    try addBracers(out, sp, s, st[@backingInt(w.bracer_st)], st[@backingInt(T.trim)], limb_segs, w.both_sleeves);
    if (w.boot) |bt| try addBoots(out, sp, s, st[@backingInt(if (bt.metal_body) T.metal else .drk)], st[@backingInt(if (bt.trim_cuff) T.trim else .metal)], limb_segs, bt.high_cut);
}
