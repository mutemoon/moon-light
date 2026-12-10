//! 弦 key poses: 悬丝脚刃凌厉鞭腿、二段旋踵劈与飞矛壁踢，附带壁挂悬索 `perch` 姿态。
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0, -0.07, 0 },
    .hip_r = .{ 0, 0, 0.16 },
    .spine = .{ -0.06, 0, -0.10 },
    .chest = .{ -0.06, 0, -0.14 },
    .head = .{ 0.08, 0.04, 0.18 },
    .hand_r = .{ 0.22, -0.34, 0.22 },
    .weapon = .{ 2.1, 0.1, 0.1 },
    .hand_l = .{ 0.30, -0.26, -0.18 },
    .shield = .{ 2.1, -0.1, -0.1 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.11, .e = .out, .p = .{ .hip = .{ -0.04, -0.10, 0 }, .hip_r = .{ 0.12, 0, -0.36 }, .chest = .{ 0.04, 0, 0.20 }, .foot_r = .{ -0.24, 0.38, 0.22 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.04, -0.11, 0 }, .hip_r = .{ 0.14, 0, -0.38 }, .chest = .{ 0.04, 0, 0.22 }, .foot_r = .{ -0.26, 0.42, 0.24 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .hip_r = .{ -0.22, 0, 0.44 }, .spine = .{ 0.10, 0, 0.24 }, .chest = .{ 0.12, 0, -0.26 }, .foot_r = .{ 0.66, 0.68, 0.06 }, .foot_l = .{ -0.10, 0.10, -0.14 }, .hand_r = .{ -0.14, -0.28, 0.26 } } },
    .{ .t = 0.32, .e = .out, .p = .{ .hip = .{ 0.07, -0.08, 0 }, .hip_r = .{ -0.18, 0, 0.40 }, .foot_r = .{ 0.56, 0.58, 0.08 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.11, .e = .out, .p = .{ .hip = .{ -0.04, -0.10, 0 }, .hip_r = .{ 0.12, 0, 0.36 }, .chest = .{ 0.04, 0, -0.20 }, .foot_l = .{ -0.24, 0.38, -0.22 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.04, -0.11, 0 }, .hip_r = .{ 0.14, 0, 0.38 }, .chest = .{ 0.04, 0, -0.22 }, .foot_l = .{ -0.26, 0.42, -0.24 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .hip_r = .{ -0.22, 0, -0.44 }, .spine = .{ 0.10, 0, -0.24 }, .chest = .{ 0.12, 0, 0.26 }, .foot_l = .{ 0.68, 0.72, -0.06 }, .foot_r = .{ -0.10, 0.10, 0.14 }, .hand_l = .{ -0.14, -0.28, -0.26 } } },
    .{ .t = 0.32, .e = .out, .p = .{ .hip = .{ 0.07, -0.08, 0 }, .hip_r = .{ -0.18, 0, -0.40 }, .foot_l = .{ 0.58, 0.60, -0.08 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

/// Q1 双切一段 (hit 0): fast forward whip-kick sweep.
pub const q: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.11, .e = .snap, .p = .{ .hip = .{ 0.08, -0.06, 0 }, .hip_r = .{ -0.26, 0, 0.50 }, .spine = .{ 0.14, 0, 0.20 }, .chest = .{ 0.12, 0, -0.26 }, .foot_l = .{ 0.70, 0.74, -0.05 }, .hand_r = .{ -0.16, -0.20, 0.28 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.22, .e = .out, .p = .{ .hip = .{ 0.06, -0.06, 0 }, .foot_l = .{ 0.56, 0.56, -0.06 } } },
    .{ .t = 0.44, .e = .io, .p = stance },
} };

/// Q2 双切二段 (kit .camille_q seg>=2): soaring spinning heel-axe kick.
pub const q2: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.06, .e = .out, .p = .{ .hip = .{ 0.06, 0.30, 0 }, .hip_r = .{ 0.12, 0, 0.30 }, .spine = .{ 0.16, 0, -0.22 }, .foot_r = .{ -0.18, 0.48, 0.20 }, .foot_l = .{ 0.10, 0.36, -0.16 } } },
    .{ .t = 0.14, .e = .snap, .p = .{ .hip = .{ 0.10, 0.18, 0 }, .hip_r = .{ -0.30, 0, -0.60 }, .spine = .{ 0.18, 0, -0.32 }, .chest = .{ 0.16, 0, 0.34 }, .foot_r = .{ 0.70, 0.82, 0.04 }, .foot_l = .{ -0.22, 0.34, -0.16 }, .hand_r = .{ -0.20, -0.18, 0.32 }, .hand_l = .{ -0.20, -0.18, -0.32 }, .fx = .{ 1.8, 0, 0 } } },
    .{ .t = 0.28, .e = .out, .p = .{ .hip = .{ 0.08, -0.06, 0 }, .foot_r = .{ 0.40, 0.30, 0.12 } } },
    .{ .t = 0.50, .e = .io, .p = stance },
} };

/// W 弧扫 (hit 0.25): low coiled crouch then wide scything outer leg arc.
pub const w: Clip = .{ .hit = 0.25, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .out, .p = .{ .hip = .{ 0, -0.24, 0 }, .hip_r = .{ 0, 0, -0.42 }, .spine = .{ -0.22, 0, -0.34 }, .chest = .{ -0.20, 0, -0.42 }, .foot_r = .{ -0.12, 0.20, 0.34 } } },
    .{ .t = 0.19, .e = .io, .p = .{ .hip = .{ 0, -0.25, 0 }, .hip_r = .{ 0, 0, -0.46 }, .spine = .{ -0.22, 0, -0.36 }, .chest = .{ -0.20, 0, -0.44 }, .foot_r = .{ -0.14, 0.22, 0.36 } } },
    .{ .t = 0.25, .e = .in, .p = .{ .hip = .{ 0.04, -0.14, 0 }, .hip_r = .{ -0.28, 0, 0.62 }, .spine = .{ 0.16, 0, 0.42 }, .chest = .{ 0.18, 0, 0.48 }, .foot_r = .{ 0.66, 0.60, 0.26 }, .hand_r = .{ -0.20, -0.20, 0.36 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 0.38, .e = .out, .p = .{ .hip = .{ 0.04, -0.12, 0 }, .hip_r = .{ -0.22, 0, 0.52 }, .foot_r = .{ 0.50, 0.44, 0.30 } } },
    .{ .t = 0.66, .e = .io, .p = stance },
} };

/// E 悬索 (hit 0.08): firing grapple cable toward wall.
pub const e: Clip = .{ .hit = 0.08, .blend_in = 0.03, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.08, .e = .in, .p = .{ .chest = .{ -0.06, 0, 0.24 }, .hand_r = .{ 0.56, 0.20, -0.04 }, .weapon = .{ -1.2, 0, 0 }, .hand_l = .{ 0.10, -0.30, -0.24 } } },
    .{ .t = 0.40, .e = .io, .p = stance },
} };

/// E2 飞矛俯冲 (kit .camille_hook seg==1): stretched horizontal lance-kick torpedo.
pub const e_dive: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = perch },
    .{ .t = 0.08, .e = .snap, .p = .{ .hip = .{ 0.16, 0.06, 0 }, .hip_r = .{ -0.36, 0, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.32, 0, 0 }, .head = .{ 0.68, 0, 0 }, .foot_r = .{ 0.62, 0.40, 0.10 }, .foot_l = .{ -0.38, 0.32, -0.12 }, .hand_r = .{ -0.24, -0.24, 0.28 }, .hand_l = .{ -0.24, -0.24, -0.28 }, .fx = .{ 1.4, 0, 0 } } },
    .{ .t = 0.24, .e = .linear, .p = .{ .hip = .{ 0.16, 0.06, 0 }, .hip_r = .{ -0.36, 0, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.32, 0, 0 }, .head = .{ 0.68, 0, 0 }, .foot_r = .{ 0.62, 0.40, 0.10 }, .foot_l = .{ -0.38, 0.32, -0.12 }, .hand_r = .{ -0.24, -0.24, 0.28 }, .hand_l = .{ -0.24, -0.24, -0.28 } } },
    .{ .t = 0.45, .e = .io, .p = stance },
} };

/// R 月牢 (hit 0): soaring airborne vault then crushing moon-cage drop.
pub const r: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ 0.06, 0.42, 0 }, .hip_r = .{ -0.24, 0, 0.28 }, .spine = .{ -0.18, 0, 0 }, .hand_r = .{ 0.24, 0.32, 0.36 }, .hand_l = .{ 0.24, 0.32, -0.36 }, .foot_r = .{ 0.24, 0.56, 0.18 }, .foot_l = .{ -0.14, 0.44, -0.18 }, .fx = .{ 1.3, 0, 0 } } },
    .{ .t = 0.28, .e = .in, .p = .{ .hip = .{ 0.08, -0.24, 0 }, .hip_r = .{ -0.12, 0, 0 }, .spine = .{ -0.24, 0, 0 }, .foot_r = .{ -0.22, 0.10, 0.22 }, .foot_l = .{ 0.26, 0.10, -0.22 }, .hand_r = .{ -0.20, -0.22, 0.36 }, .hand_l = .{ -0.20, -0.22, -0.36 }, .fx = .{ 1.8, 0, 0 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

pub const perch: rig.Pose = .{ .hip = .{ -0.10, -0.36, 0 }, .hip_r = .{ 0.12, 0, 0 }, .spine = .{ -0.28, 0, 0.06 }, .chest = .{ -0.24, 0, 0.10 }, .head = .{ 0.52, 0, -0.10 }, .hand_r = .{ 0.32, -0.16, 0.20 }, .weapon = .{ 1.9, 0.2, 0.1 }, .hand_l = .{ 0.26, -0.28, -0.16 }, .foot_r = .{ -0.22, 0.14, 0.14 }, .foot_l = .{ -0.02, 0.10, -0.14 }, .toe = .{ 0.45, 0.35, 0 } };
pub const dash: rig.Pose = .{ .hip = .{ 0.14, -0.10, 0 }, .hip_r = .{ -0.34, 0, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.30, 0, -0.10 }, .head = .{ 0.68, 0, 0.10 }, .hand_r = .{ -0.24, -0.28, 0.26 }, .weapon = .{ 1.9, 0.2, 0.2 }, .hand_l = .{ -0.24, -0.28, -0.26 }, .foot_r = .{ 0.52, 0.32, 0.12 }, .foot_l = .{ -0.36, 0.28, -0.12 }, .toe = .{ -0.8, -0.5, 0 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.55, .e = .io, .p = .{ .chest = .{ -0.02, 0, 0.24 }, .head = .{ 0.06, 0, -0.30 }, .foot_r = .{ 0.22, 0.26, 0.20 } } },
    .{ .t = 1.15, .e = .io, .p = .{ .chest = .{ -0.04, 0, -0.18 }, .head = .{ 0.06, 0, 0.22 }, .foot_r = .{ -0.14, 0.10, 0.20 }, .foot_l = .{ 0.24, 0.16, -0.18 } } },
    .{ .t = 1.80, .e = .io, .p = stance },
} };

/// Looping recall: poised one-leg balance with right blade-leg cocked in guard.
const recall_base: rig.Pose = .{
    .hip = .{ 0, -0.06, 0 },
    .hip_r = .{ 0, 0, 0.22 },
    .spine = .{ -0.04, 0, -0.10 },
    .chest = .{ -0.04, 0, -0.14 },
    .head = .{ 0.06, 0, 0.14 },
    .hand_r = .{ 0.18, -0.24, 0.34 },
    .weapon = .{ 2.1, 0.1, 0.1 },
    .hand_l = .{ 0.18, -0.24, -0.34 },
    .shield = .{ 2.1, -0.1, -0.1 },
    .foot_r = .{ 0.18, 0.32, 0.18 },
};
pub const recall: Clip = .{ .hit = 0, .blend_in = 0.22, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = recall_base },
    .{ .t = 1.1, .e = .io, .p = .{ .hip = .{ 0, -0.04, 0 }, .hip_r = .{ 0, 0, 0.22 }, .spine = .{ 0.0, 0, -0.10 }, .chest = .{ 0.0, 0, -0.14 }, .head = .{ 0.02, 0, 0.14 }, .hand_r = .{ 0.18, -0.20, 0.36 }, .weapon = .{ 2.1, 0.1, 0.1 }, .hand_l = .{ 0.18, -0.20, -0.36 }, .shield = .{ 2.1, -0.1, -0.1 }, .foot_r = .{ 0.18, 0.36, 0.18 } } },
    .{ .t = 2.2, .e = .io, .p = recall_base },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .hip = .{ -0.04, -0.08, 0 }, .spine = .{ 0.20, 0, -0.12 }, .chest = .{ 0.20, 0, -0.12 } } },
    .{ .t = 0.52, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{
    .stance = stance,
    .attack_a = &attack_a,
    .attack_b = &attack_b,
    .casts = casts,
    .fidget = &fidget,
    .death = &death,
    .dash = dash,
    .perch = perch,
    .recall = &recall,
    .lean = 0.16,
    .weapon_tip = .{ 0.30, 0.42, 0 },
    .offhand_tip = .{ 0, 0.34, 0 },
    .kick_trail = true,
    .gait = .{ .stride_k = 1.25, .stance = 0.52, .width = 0.75, .lift = 0.55, .drop = 0.4, .sway = 0.5, .torso_pitch = -0.10, .hand_r = .{ 0.10, -0.36, 0.24 }, .hand_l = .{ 0.10, -0.36, -0.24 }, .weapon = .{ 2.20, 0.15, 0.10 }, .shield = .{ 2.20, -0.15, -0.10 } },
};

comptime {
    const def = data.hero(.camille);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
