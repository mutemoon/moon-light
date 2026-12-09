//! 9 modular weaponless, hairless base outfits baked in Game bind space with GPU `pal_slot` tags.
//! Palette slots: 1=skin, 4=cloth_pri, 5=cloth_sec, 6=cloth_drk, 7=metal, 8=trim, 9=accent.
//! Rule: every `addLoftedTube` stays on ONE `pal_slot` to avoid GPU vertex-slot interpolation bands.
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;
const GameBone = hs.GameBone;

fn shade(k: f32) [3]f32 {
    const lin = std.math.pow(f32, k, 2.2);
    return .{ lin, lin, lin };
}

fn slotStyle(slot: u8, mul: f32, metal: f32, rough: f32, ao: f32, edge: f32, team: f32, emissive: f32) mu.PartStyle {
    const fam_id: u8 = if (emissive > 0.05) hs.Fam.glow else if (metal > 0.4) hs.Fam.anime_metal else if (slot == 1) hs.Fam.anime_skin else hs.Fam.anime_cloth;
    const mat_id: u8 = if (emissive > 0.05) hs.MatId.anime_glow else if (team > 0.1) hs.MatId.anime_cloth_team else if (metal > 0.4) hs.MatId.anime_metal else if (slot == 1) hs.MatId.anime_skin else hs.MatId.anime_cloth;
    return .{
        .col = shade(mul),
        .emissive = emissive,
        .metal = metal,
        .rough = rough,
        .ao = ao,
        .edge = edge,
        .mat_id = mat_id,
        .fam_id = fam_id,
        .team_frac = team,
        .pal_slot = slot,
    };
}

const Styles = struct {
    pri: mu.PartStyle,
    sec: mu.PartStyle,
    drk: mu.PartStyle,
    metal: mu.PartStyle,
    trim: mu.PartStyle,
    accent: mu.PartStyle,
    accent_robe: mu.PartStyle,
    team: mu.PartStyle,
    skin: mu.PartStyle,

    fn init() Styles {
        return .{
            .pri = slotStyle(4, 1.0, 0.0, 0.62, 0.90, 0.50, 0.0, 0.0),
            .sec = slotStyle(5, 1.0, 0.0, 0.65, 0.92, 0.48, 0.0, 0.0),
            .drk = slotStyle(6, 1.0, 0.0, 0.70, 0.88, 0.44, 0.0, 0.0),
            .metal = slotStyle(7, 1.0, 0.78, 0.32, 0.90, 0.64, 0.0, 0.0),
            .trim = slotStyle(8, 1.0, 0.88, 0.26, 0.95, 0.72, 0.0, 0.0),
            .accent = slotStyle(9, 1.0, 0.0, 0.34, 0.96, 0.60, 0.0, 0.22),
            .accent_robe = slotStyle(9, 1.0, 0.0, 0.42, 0.94, 0.58, 0.0, 0.14),
            .team = slotStyle(4, 1.0, 0.0, 0.58, 0.94, 0.52, 0.24, 0.0),
            .skin = slotStyle(1, 1.0, 0.0, 0.46, 0.92, 0.42, 0.0, 0.0),
        };
    }
};

fn addCollarAndBelt(out: *BakeMesh, sp: spec.CharSpec, s: f32, st: Styles, segs: usize, collar_h: f32, belt_w: f32) !void {
    const y_clav = sp.y_clavicle * s;
    const y_neck = sp.y_neck_base * s;
    const collar_rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(0.002, y_clav - 0.008, 0), .rx = sp.neck_rz * s + 0.020, .rz = sp.neck_rx * s + 0.020, .st = st.sec, .b0 = .chest, .w0 = 0.7, .b1 = .neck },
        .{ .center = Vec3.init(-0.004, y_neck + collar_h, 0), .rx = sp.neck_rz * s + 0.017, .rz = sp.neck_rx * s + 0.017, .st = st.sec, .b0 = .neck, .w0 = 0.8, .b1 = .chest },
    };
    try mu.addLoftedTube(out, &collar_rings, segs, false, true);

    // Narrow team-tinted sash belt (single pal_slot = 4, team_frac = 0.24) + snug upper trim rim
    const y_waist = sp.y_waist * s;
    const wx = sp.waist_rz * s + 0.032;
    const wz = sp.waist_rx * s + 0.032;
    const belt_rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(0.004, y_waist - belt_w * 0.5, 0), .rx = wx * 1.04, .rz = wz * 1.04, .st = st.team, .b0 = .spine, .w0 = 0.75, .b1 = .hips },
        .{ .center = Vec3.init(0.006, y_waist + belt_w * 0.5, 0), .rx = wx * 1.04, .rz = wz * 1.04, .st = st.team, .b0 = .spine, .w0 = 0.65, .b1 = .chest },
    };
    try mu.addLoftedTube(out, &belt_rings, segs, false, true);

    const rim_rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(0.005, y_waist + belt_w * 0.36, 0), .rx = wx * 1.06, .rz = wz * 1.06, .st = st.trim, .b0 = .spine, .w0 = 0.65, .b1 = .chest },
        .{ .center = Vec3.init(0.005, y_waist + belt_w * 0.62, 0), .rx = wx * 1.05, .rz = wz * 1.05, .st = st.trim, .b0 = .spine, .w0 = 0.65, .b1 = .chest },
    };
    try mu.addLoftedTube(out, &rim_rings, segs, false, true);

    // Offset belt jewel clasp slightly right (+z)
    const buckle = Vec3.init(wx + 0.010, y_waist, 0.024);
    try mu.addCylinderLimb(out, buckle.add(Vec3.init(0, -0.024, -0.020)), buckle.add(Vec3.init(0, 0.024, -0.020)), .{ 0.014, 0.024 }, .{ 0.014, 0.024 }, 6, st.trim, .spine);
    try mu.addCylinderLimb(out, buckle.add(Vec3.init(0.007, -0.014, -0.020)), buckle.add(Vec3.init(0.007, 0.014, -0.020)), .{ 0.010, 0.013 }, .{ 0.010, 0.013 }, 6, st.accent, .spine);
}

fn addBoots(out: *BakeMesh, sp: spec.CharSpec, s: f32, st_boot: mu.PartStyle, st_cuff: mu.PartStyle, segs: usize, high_cut: bool) !void {
    const sides = [_]struct { side: f32, thigh: GameBone, shin: GameBone, foot: GameBone }{
        .{ .side = -1.0, .thigh = .thigh_l, .shin = .shin_l, .foot = .foot_l },
        .{ .side = 1.0, .thigh = .thigh_r, .shin = .shin_r, .foot = .foot_r },
    };
    for (sides) |sd| {
        const z = sd.side * sp.hip_x * s * 0.90;
        const y_ankle = sp.y_ankle * s;
        const y_knee = sp.y_knee * s;
        const y_top = if (high_cut) (sp.y_knee + (sp.y_crotch - sp.y_knee) * (if (sd.side > 0) @as(f32, 0.44) else 0.34)) * s else (sp.y_knee + 0.02) * s;
        const r_ank = @max(sp.ankle_rx, sp.ankle_rz) * s + 0.008;
        const r_calf = @max(sp.calf_rx, sp.calf_rz) * s + 0.009;
        const r_knee = sp.knee_r * s + 0.009;
        const r_top = if (high_cut) sp.thigh_rx * s + 0.010 else r_knee + 0.004;
        // Single pal_slot (`st_boot`) across entire boot shaft (no cross-ring bleed!)
        const rings = [_]mu.RingSpec{
            .{ .center = Vec3.init(0.0, y_ankle, z), .rx = r_ank, .rz = r_ank, .st = st_boot, .b0 = sd.foot, .w0 = 0.65, .b1 = sd.shin },
            .{ .center = Vec3.init(-0.004, sp.y_calf_peak * s, z), .rx = r_calf, .rz = r_calf, .st = st_boot, .b0 = sd.shin },
            .{ .center = Vec3.init(0.005, y_knee, z), .rx = r_knee, .rz = r_knee, .st = st_boot, .b0 = sd.shin, .w0 = 0.75, .b1 = sd.thigh },
            .{ .center = Vec3.init(0.0, y_top, z), .rx = r_top, .rz = r_top, .st = st_boot, .b0 = if (high_cut) sd.thigh else sd.shin },
        };
        try mu.addLoftedTube(out, &rings, segs, false, true);

        // Separate 3cm cuff trim band at top of boot (single `st_cuff` slot!)
        const cuff_b = if (high_cut) sd.thigh else sd.shin;
        const cuff = [_]mu.RingSpec{
            .{ .center = Vec3.init(0, y_top - 0.022, z), .rx = r_top + 0.005, .rz = r_top + 0.005, .st = st_cuff, .b0 = cuff_b },
            .{ .center = Vec3.init(0, y_top + 0.010, z), .rx = r_top + 0.006, .rz = r_top + 0.006, .st = st_cuff, .b0 = cuff_b },
        };
        try mu.addLoftedTube(out, &cuff, segs, false, true);

        // Grounded boot sole & rounded toe cap
        const f_len = sp.foot_len * s;
        const sole_rings = [_]mu.RingSpec{
            .{ .center = Vec3.init(-0.032, 0.010, z), .rx = 0.042 * s, .rz = 0.046 * s, .st = st_boot, .b0 = sd.foot },
            .{ .center = Vec3.init(f_len * 0.42, 0.010, z), .rx = 0.044 * s, .rz = 0.044 * s, .st = st_boot, .b0 = sd.foot },
            .{ .center = Vec3.init(f_len * 0.92, 0.020, z), .rx = 0.024 * s, .rz = 0.030 * s, .st = st_boot, .b0 = sd.foot },
        };
        try mu.addLoftedTube(out, &sole_rings, segs, true, true);
    }
}

fn addAsymPauldrons(out: *BakeMesh, sp: spec.CharSpec, s: f32, st: Styles, segs: usize, heavy: bool) !void {
    const y_sh = sp.y_shoulder * s;
    const z_sh = sp.shoulder_x * s;
    const sc: f32 = if (heavy) 1.32 else 0.90;
    const l_p = [_]mu.RingSpec{
        .{ .center = Vec3.init(0, y_sh + 0.070 * sc, -z_sh - 0.02 * sc), .rx = 0.062 * sc, .rz = 0.042 * sc, .st = st.metal, .b0 = .chest, .w0 = 0.55, .b1 = .arm_l },
        .{ .center = Vec3.init(0, y_sh + 0.014 * sc, -z_sh - 0.072 * sc), .rx = 0.090 * sc, .rz = 0.066 * sc, .st = st.metal, .b0 = .arm_l, .w0 = 0.65, .b1 = .chest },
        .{ .center = Vec3.init(0, y_sh - 0.060 * sc, -z_sh - 0.105 * sc), .rx = 0.078 * sc, .rz = 0.052 * sc, .st = st.metal, .b0 = .arm_l, .w0 = 0.85, .b1 = .chest },
    };
    try mu.addLoftedTube(out, &l_p, segs, true, false);
    const l_trim = [_]mu.RingSpec{
        .{ .center = Vec3.init(0, y_sh + 0.056 * sc, -z_sh - 0.03 * sc), .rx = 0.070 * sc, .rz = 0.048 * sc, .st = st.trim, .b0 = .arm_l, .w0 = 0.6, .b1 = .chest },
        .{ .center = Vec3.init(0, y_sh + 0.036 * sc, -z_sh - 0.05 * sc), .rx = 0.084 * sc, .rz = 0.060 * sc, .st = st.trim, .b0 = .arm_l, .w0 = 0.6, .b1 = .chest },
    };
    try mu.addLoftedTube(out, &l_trim, segs, false, true);

    const r_sc = sc * 0.68;
    const r_p = [_]mu.RingSpec{
        .{ .center = Vec3.init(0, y_sh + 0.052 * r_sc, z_sh + 0.018 * r_sc), .rx = 0.054 * r_sc, .rz = 0.038 * r_sc, .st = st.metal, .b0 = .chest, .w0 = 0.5, .b1 = .arm_r },
        .{ .center = Vec3.init(0, y_sh - 0.032 * r_sc, z_sh + 0.072 * r_sc), .rx = 0.070 * r_sc, .rz = 0.048 * r_sc, .st = st.metal, .b0 = .arm_r, .w0 = 0.75, .b1 = .chest },
    };
    try mu.addLoftedTube(out, &r_p, segs, true, false);
}

fn addBracers(out: *BakeMesh, sp: spec.CharSpec, s: f32, st_main: mu.PartStyle, st_trim: mu.PartStyle, segs: usize, both_sleeves: bool) !void {
    const sides = [_]struct { side: f32, arm: GameBone, fore: GameBone }{
        .{ .side = -1.0, .arm = .arm_l, .fore = .fore_l },
        .{ .side = 1.0, .arm = .arm_r, .fore = .fore_r },
    };
    for (sides) |sd| {
        const z = sd.side * sp.shoulder_x * s;
        const y_sh = sp.y_shoulder * s;
        const y_el = (sp.y_shoulder - sp.upper_arm_len) * s;
        const y_wr = (sp.y_shoulder - sp.upper_arm_len - sp.forearm_len) * s;
        const r_u = 0.040 * s;
        const r_w = 0.031 * s;
        if (both_sleeves) {
            const sleeve = [_]mu.RingSpec{
                .{ .center = Vec3.init(0, y_sh, z), .rx = r_u + 0.008, .rz = r_u + 0.008, .st = st_main, .b0 = sd.arm, .w0 = 0.75, .b1 = .chest },
                .{ .center = Vec3.init(0, y_el + 0.01, z), .rx = r_w + 0.010, .rz = r_w + 0.010, .st = st_main, .b0 = sd.fore, .w0 = 0.65, .b1 = sd.arm },
                .{ .center = Vec3.init(0, y_wr + 0.03, z), .rx = r_w + 0.012, .rz = r_w + 0.012, .st = st_main, .b0 = sd.fore },
            };
            try mu.addLoftedTube(out, &sleeve, segs, false, true);
        }
        const cuff = [_]mu.RingSpec{
            .{ .center = Vec3.init(0, y_el * 0.35 + y_wr * 0.65, z), .rx = r_w + 0.013, .rz = r_w + 0.013, .st = st_trim, .b0 = sd.fore },
            .{ .center = Vec3.init(0, y_wr + 0.016, z), .rx = r_w + 0.011, .rz = r_w + 0.011, .st = st_trim, .b0 = sd.fore },
        };
        try mu.addLoftedTube(out, &cuff, segs, false, true);
    }
}

/// Narrow tapered front/back tab (no stiff square side boards!).
fn addFrontBackTabs(out: *BakeMesh, sp: spec.CharSpec, s: f32, st: Styles, len_f: f32, len_b: f32, w: f32) !void {
    const y_w = sp.y_waist * s;
    const hr_x = sp.hip_rz_back * s + 0.028;
    const tabs = [_]struct { dir_x: f32, l: f32, w0: f32, w1: f32, bone: GameBone, part: mu.PartStyle }{
        .{ .dir_x = 1.0, .l = len_f, .w0 = w * 0.75, .w1 = w * 0.42, .bone = .skirt_f, .part = st.sec },
        .{ .dir_x = -1.0, .l = len_b, .w0 = w * 1.15, .w1 = w * 0.85, .bone = .skirt_b, .part = st.pri },
    };
    for (tabs) |p| {
        if (p.l <= 0.02) continue;
        const right = Vec3.init(0, 0, p.dir_x);
        const out_n = Vec3.init(p.dir_x, 0, 0);
        const top = Vec3.init(p.dir_x * hr_x, y_w - 0.01, 0);
        const mid = top.add(out_n.mul(0.032)).add(Vec3.init(0, -p.l * 0.5, 0));
        const bot = top.add(out_n.mul(0.056)).add(Vec3.init(0, -p.l, 0));
        try mu.addTwoSidedRibbon(out, &.{
            .{ .p = top, .right = right, .half_w = p.w0, .thick = 0.010, .st_front = p.part, .st_back = st.drk, .st_edge = st.trim, .b0 = p.bone, .w0 = 0.7, .b1 = .hips, .arch = 0.014 },
            .{ .p = mid, .right = right, .half_w = (p.w0 + p.w1) * 0.5, .thick = 0.009, .st_front = p.part, .st_back = st.drk, .st_edge = st.trim, .b0 = p.bone, .arch = 0.018 },
            .{ .p = bot, .right = right, .half_w = p.w1, .thick = 0.008, .st_front = p.part, .st_back = st.drk, .st_edge = st.trim, .b0 = p.bone, .arch = 0.012 },
        });
    }
}

/// Fitted flared skirt/robe tube hugging hips with soft cylindrical drape (replaces boxy slabs).
fn addLoftedSkirt(out: *BakeMesh, sp: spec.CharSpec, s: f32, st_main: mu.PartStyle, st_hem: mu.PartStyle, segs: usize, y_bot: f32, flare: f32) !void {
    const y_w = sp.y_waist * s;
    const y_h = sp.y_hip_wide * s;
    const hx = @max(sp.hip_rz_front, sp.hip_rz_back) * s + 0.028;
    const hz = sp.hip_rx * s + 0.028;
    const rings = [_]mu.RingSpec{
        .{ .center = Vec3.init(0, y_bot, 0), .rx = hx * flare, .rz = hz * flare, .st = st_main, .b0 = .skirt_b, .w0 = 0.55, .b1 = .hips },
        .{ .center = Vec3.init(0, (y_bot + y_h) * 0.5, 0), .rx = hx * (1.0 + (flare - 1.0) * 0.5), .rz = hz * (1.0 + (flare - 1.0) * 0.5), .st = st_main, .b0 = .hips, .w0 = 0.75, .b1 = .skirt_b },
        .{ .center = Vec3.init(0.002, y_h, 0), .rx = hx * 1.04, .rz = hz * 1.04, .st = st_main, .b0 = .hips },
        .{ .center = Vec3.init(0.005, y_w, 0), .rx = sp.waist_rz * s + 0.026, .rz = sp.waist_rx * s + 0.026, .st = st_main, .b0 = .spine },
    };
    try mu.addLoftedTube(out, &rings, segs, false, false);

    // Narrow separate hem trim band at bottom
    const hem = [_]mu.RingSpec{
        .{ .center = Vec3.init(0, y_bot, 0), .rx = hx * flare + 0.006, .rz = hz * flare + 0.006, .st = st_hem, .b0 = .skirt_b, .w0 = 0.55, .b1 = .hips },
        .{ .center = Vec3.init(0, y_bot + 0.045, 0), .rx = hx * (flare * 0.97) + 0.006, .rz = hz * (flare * 0.97) + 0.006, .st = st_hem, .b0 = .skirt_b, .w0 = 0.55, .b1 = .hips },
    };
    try mu.addLoftedTube(out, &hem, segs, false, true);
}

pub fn buildArchetypeOutfit(out: *BakeMesh, arch: hs.BodyArchetype, sp: spec.CharSpec, hr: hs.HangRig, lod_level: u8) !void {
    const st = Styles.init();
    const s = hr.scale;
    const segs: usize = if (lod_level == 0) 14 else 10;
    const limb_segs: usize = if (lod_level == 0) 10 else 8;

    const chest_rx = sp.chest_rz * s + 0.026;
    const chest_rz = sp.chest_rx * s + 0.024;
    const waist_rx = sp.waist_rz * s + 0.020;
    const waist_rz = sp.waist_rx * s + 0.020;
    const hip_rx = @max(sp.hip_rz_front, sp.hip_rz_back) * s + 0.024;
    const hip_rz = sp.hip_rx * s + 0.024;

    const y_hip = sp.y_hip_wide * s;
    const y_waist = sp.y_waist * s;
    const y_under = sp.y_underbust * s;
    const y_bust = sp.y_bust * s;
    const y_clav = sp.y_clavicle * s;

    switch (arch) {
        .body_female_slim => {
            const bodice = [_]mu.RingSpec{
                .{ .center = Vec3.init(0, y_hip + 0.03, 0), .rx = hip_rx * 0.98, .rz = hip_rz * 0.98, .st = st.pri, .b0 = .hips, .w0 = 0.8, .b1 = .spine },
                .{ .center = Vec3.init(0.008, y_waist, 0), .rx = waist_rx, .rz = waist_rz, .st = st.pri, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
                .{ .center = Vec3.init(0.006, y_under, 0), .rx = chest_rx * 0.95, .rz = chest_rz * 0.95, .st = st.pri, .b0 = .chest, .w0 = 0.85, .b1 = .spine },
                .{ .center = Vec3.init(0.002, y_bust, 0), .rx = chest_rx, .rz = chest_rz, .st = st.pri, .b0 = .chest },
                .{ .center = Vec3.init(-0.004, y_clav - 0.02, 0), .rx = chest_rx * 0.78, .rz = chest_rz * 0.80, .st = st.pri, .b0 = .chest },
            };
            try mu.addLoftedTube(out, &bodice, segs, false, true);
            try addLoftedSkirt(out, sp, s, st.pri, st.trim, segs, (sp.y_hip_wide - 0.14) * s, 1.18);
            try addFrontBackTabs(out, sp, s, st, 0.20 * s, 0.30 * s, 0.08 * s);
            try addCollarAndBelt(out, sp, s, st, segs, 0.014, 0.054);
            try addBracers(out, sp, s, st.pri, st.trim, limb_segs, false);
            try addBoots(out, sp, s, st.drk, st.trim, limb_segs, true);
        },
        .body_female_robe => {
            const bodice = [_]mu.RingSpec{
                .{ .center = Vec3.init(0, y_hip, 0), .rx = hip_rx * 1.02, .rz = hip_rz * 1.02, .st = st.pri, .b0 = .hips, .w0 = 0.8, .b1 = .spine },
                .{ .center = Vec3.init(0.008, y_waist, 0), .rx = waist_rx, .rz = waist_rz, .st = st.pri, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
                .{ .center = Vec3.init(0.004, y_bust, 0), .rx = chest_rx, .rz = chest_rz, .st = st.pri, .b0 = .chest },
                .{ .center = Vec3.init(-0.004, y_clav, 0), .rx = chest_rx * 0.82, .rz = chest_rz * 0.84, .st = st.pri, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
            };
            try mu.addLoftedTube(out, &bodice, segs, false, true);
            try addLoftedSkirt(out, sp, s, st.pri, st.trim, segs, (sp.y_calf_peak + 0.06) * s, 1.48);
            try addFrontBackTabs(out, sp, s, st, 0.42 * s, 0.50 * s, 0.095 * s);
            try addCollarAndBelt(out, sp, s, st, segs, 0.024, 0.068);
            try addBracers(out, sp, s, st.sec, st.trim, limb_segs, false);
            try addBoots(out, sp, s, st.drk, st.trim, limb_segs, false);
        },
        .body_female_armor => {
            const armor = [_]mu.RingSpec{
                .{ .center = Vec3.init(0, y_hip, 0), .rx = hip_rx * 1.02, .rz = hip_rz * 1.02, .st = st.metal, .b0 = .hips, .w0 = 0.8, .b1 = .spine },
                .{ .center = Vec3.init(0.008, y_waist, 0), .rx = waist_rx * 1.03, .rz = waist_rz * 1.03, .st = st.metal, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
                .{ .center = Vec3.init(0.006, y_bust, 0), .rx = chest_rx * 1.06, .rz = chest_rz * 1.05, .st = st.metal, .b0 = .chest },
                .{ .center = Vec3.init(-0.006, y_clav, 0), .rx = chest_rx * 0.88, .rz = chest_rz * 0.88, .st = st.metal, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
            };
            try mu.addLoftedTube(out, &armor, segs, false, true);
            try addLoftedSkirt(out, sp, s, st.pri, st.trim, segs, (sp.y_hip_wide - 0.16) * s, 1.24);
            try addFrontBackTabs(out, sp, s, st, 0.28 * s, 0.36 * s, 0.085 * s);
            try addCollarAndBelt(out, sp, s, st, segs, 0.020, 0.064);
            try addAsymPauldrons(out, sp, s, st, limb_segs, false);
            try addBracers(out, sp, s, st.metal, st.trim, limb_segs, false);
            try addBoots(out, sp, s, st.metal, st.trim, limb_segs, true);
        },
        .body_male_agile => {
            const doublet = [_]mu.RingSpec{
                .{ .center = Vec3.init(0, y_hip - 0.04, 0), .rx = hip_rx * 1.02, .rz = hip_rz * 1.02, .st = st.pri, .b0 = .hips, .w0 = 0.8, .b1 = .spine },
                .{ .center = Vec3.init(0.008, y_waist, 0), .rx = waist_rx * 1.03, .rz = waist_rz * 1.03, .st = st.pri, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
                .{ .center = Vec3.init(0.004, y_bust, 0), .rx = chest_rx * 1.03, .rz = chest_rz * 1.03, .st = st.pri, .b0 = .chest },
                .{ .center = Vec3.init(-0.006, y_clav, 0), .rx = chest_rx * 0.85, .rz = chest_rz * 0.85, .st = st.pri, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
            };
            try mu.addLoftedTube(out, &doublet, segs, false, true);
            try addFrontBackTabs(out, sp, s, st, 0.22 * s, 0.28 * s, 0.075 * s);
            try addCollarAndBelt(out, sp, s, st, segs, 0.022, 0.064);
            try addAsymPauldrons(out, sp, s, st, limb_segs, false);
            try addBracers(out, sp, s, st.metal, st.trim, limb_segs, false);
            try addBoots(out, sp, s, st.drk, st.trim, limb_segs, false);
        },
        .body_male_robe => {
            const coat = [_]mu.RingSpec{
                .{ .center = Vec3.init(0, y_hip, 0), .rx = hip_rx * 1.05, .rz = hip_rz * 1.05, .st = st.pri, .b0 = .hips, .w0 = 0.8, .b1 = .spine },
                .{ .center = Vec3.init(0.008, y_waist, 0), .rx = waist_rx * 1.04, .rz = waist_rz * 1.04, .st = st.pri, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
                .{ .center = Vec3.init(0.004, y_bust, 0), .rx = chest_rx * 1.04, .rz = chest_rz * 1.04, .st = st.pri, .b0 = .chest },
                .{ .center = Vec3.init(-0.006, y_clav, 0), .rx = chest_rx * 0.86, .rz = chest_rz * 0.86, .st = st.pri, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
            };
            try mu.addLoftedTube(out, &coat, segs, false, true);
            try addLoftedSkirt(out, sp, s, st.pri, st.trim, segs, sp.y_knee * s, 1.32);
            try addFrontBackTabs(out, sp, s, st, 0.36 * s, 0.46 * s, 0.090 * s);
            try addCollarAndBelt(out, sp, s, st, segs, 0.042, 0.076);
            try addBracers(out, sp, s, st.pri, st.trim, limb_segs, true);
            try addBoots(out, sp, s, st.drk, st.trim, limb_segs, false);
        },
        .body_male_heavy => {
            const plate = [_]mu.RingSpec{
                .{ .center = Vec3.init(0, y_hip, 0), .rx = hip_rx * 1.08, .rz = hip_rz * 1.08, .st = st.metal, .b0 = .hips, .w0 = 0.8, .b1 = .spine },
                .{ .center = Vec3.init(0.010, y_waist, 0), .rx = waist_rx * 1.08, .rz = waist_rz * 1.08, .st = st.metal, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
                .{ .center = Vec3.init(0.008, y_bust, 0), .rx = chest_rx * 1.14, .rz = chest_rz * 1.12, .st = st.metal, .b0 = .chest },
                .{ .center = Vec3.init(-0.006, y_clav, 0), .rx = chest_rx * 0.94, .rz = chest_rz * 0.94, .st = st.metal, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
            };
            try mu.addLoftedTube(out, &plate, segs, false, true);
            try mu.addCylinderLimb(out, Vec3.init(chest_rx * 1.14, y_bust - 0.02, -0.02), Vec3.init(chest_rx * 1.14, y_bust + 0.04, -0.02), .{ 0.022, 0.022 }, .{ 0.018, 0.018 }, 6, st.accent, .chest);
            try addFrontBackTabs(out, sp, s, st, 0.28 * s, 0.34 * s, 0.105 * s);
            try addCollarAndBelt(out, sp, s, st, segs, 0.030, 0.084);
            try addAsymPauldrons(out, sp, s, st, limb_segs, true);
            try addBracers(out, sp, s, st.metal, st.trim, limb_segs, true);
            try addBoots(out, sp, s, st.metal, st.trim, limb_segs, false);
        },
        .body_yordle => {
            const tunic = [_]mu.RingSpec{
                .{ .center = Vec3.init(0, y_hip - 0.03, 0), .rx = hip_rx * 1.12, .rz = hip_rz * 1.12, .st = st.pri, .b0 = .hips, .w0 = 0.8, .b1 = .spine },
                .{ .center = Vec3.init(0.008, y_waist, 0), .rx = waist_rx * 1.10, .rz = waist_rz * 1.10, .st = st.pri, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
                .{ .center = Vec3.init(0.004, y_bust, 0), .rx = chest_rx * 1.08, .rz = chest_rz * 1.08, .st = st.pri, .b0 = .chest },
                .{ .center = Vec3.init(-0.004, y_clav, 0), .rx = chest_rx * 0.88, .rz = chest_rz * 0.88, .st = st.pri, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
            };
            try mu.addLoftedTube(out, &tunic, segs, false, true);
            try addCollarAndBelt(out, sp, s, st, segs, 0.018, 0.072);
            try addBracers(out, sp, s, st.pri, st.trim, limb_segs, true);
            try addBoots(out, sp, s, st.drk, st.trim, limb_segs, false);
        },
        .body_beast => {
            const harness = [_]mu.RingSpec{
                .{ .center = Vec3.init(0, y_hip, 0), .rx = hip_rx * 1.06, .rz = hip_rz * 1.06, .st = st.pri, .b0 = .hips, .w0 = 0.8, .b1 = .spine },
                .{ .center = Vec3.init(0.010, y_waist, 0), .rx = waist_rx * 1.06, .rz = waist_rz * 1.06, .st = st.pri, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
                .{ .center = Vec3.init(0.010, y_under, 0), .rx = chest_rx * 1.02, .rz = chest_rz * 1.02, .st = st.pri, .b0 = .chest },
            };
            try mu.addLoftedTube(out, &harness, segs, false, true);
            try mu.addCylinderLimb(out, Vec3.init(0.02, y_hip + 0.08, -chest_rz * 0.82), Vec3.init(0.02, y_clav + 0.02, chest_rz * 0.82), .{ 0.036, 0.036 }, .{ 0.036, 0.036 }, 6, st.trim, .chest);
            try addAsymPauldrons(out, sp, s, st, limb_segs, false);
            try addFrontBackTabs(out, sp, s, st, 0.28 * s, 0.34 * s, 0.11 * s);
            try addCollarAndBelt(out, sp, s, st, segs, 0.012, 0.088);
            try addBracers(out, sp, s, st.metal, st.trim, limb_segs, false);
            try addBoots(out, sp, s, st.drk, st.metal, limb_segs, false);
        },
        .body_floating => {
            const bodice = [_]mu.RingSpec{
                .{ .center = Vec3.init(0, y_hip, 0), .rx = hip_rx * 1.02, .rz = hip_rz * 1.02, .st = st.pri, .b0 = .hips },
                .{ .center = Vec3.init(0.006, y_waist, 0), .rx = waist_rx * 1.02, .rz = waist_rz * 1.02, .st = st.pri, .b0 = .spine, .w0 = 0.7, .b1 = .chest },
                .{ .center = Vec3.init(0.004, y_bust, 0), .rx = chest_rx * 1.02, .rz = chest_rz * 1.02, .st = st.pri, .b0 = .chest },
                .{ .center = Vec3.init(-0.006, y_clav, 0), .rx = chest_rx * 0.84, .rz = chest_rz * 0.84, .st = st.pri, .b0 = .chest, .w0 = 0.85, .b1 = .neck },
            };
            try mu.addLoftedTube(out, &bodice, segs, false, true);
            try addLoftedSkirt(out, sp, s, st.pri, st.accent_robe, segs, (sp.y_ankle + 0.10) * s, 1.50);
            try addFrontBackTabs(out, sp, s, st, 0.44 * s, 0.56 * s, 0.095 * s);
            try addCollarAndBelt(out, sp, s, st, segs, 0.044, 0.064);
            try addBracers(out, sp, s, st.pri, st.trim, limb_segs, true);
        },
    }
}
