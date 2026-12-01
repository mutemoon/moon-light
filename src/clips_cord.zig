//! 弦 key poses: 悬丝脚刃凌厉鞭腿与旋身踢击，附带壁挂悬索 `perch` 姿态。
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
    .{ .t = 0.14, .e = .io, .p = .{ .hip = .{ -0.04, -0.10, 0 }, .hip_r = .{ 0.12, 0, -0.36 }, .chest = .{ 0.04, 0, 0.20 }, .foot_r = .{ -0.24, 0.38, 0.22 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .hip_r = .{ -0.22, 0, 0.44 }, .spine = .{ 0.10, 0, 0.24 }, .chest = .{ 0.12, 0, -0.26 }, .foot_r = .{ 0.62, 0.62, 0.06 }, .foot_l = .{ -0.10, 0.10, -0.14 }, .hand_r = .{ -0.14, -0.28, 0.26 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .io, .p = .{ .hip = .{ -0.04, -0.10, 0 }, .hip_r = .{ 0.12, 0, 0.36 }, .chest = .{ 0.04, 0, -0.20 }, .foot_l = .{ -0.24, 0.38, -0.22 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .hip_r = .{ -0.22, 0, -0.44 }, .spine = .{ 0.10, 0, -0.24 }, .chest = .{ 0.12, 0, 0.26 }, .foot_l = .{ 0.64, 0.66, -0.06 }, .foot_r = .{ -0.10, 0.10, 0.14 }, .hand_l = .{ -0.14, -0.28, -0.26 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

/// Q 双切 (hit 0): whip-kick sweep forward.
pub const q: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ 0.08, -0.06, 0 }, .hip_r = .{ -0.26, 0, 0.50 }, .spine = .{ 0.14, 0, 0.20 }, .foot_l = .{ 0.68, 0.72, -0.05 }, .hand_r = .{ -0.16, -0.20, 0.28 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.42, .e = .io, .p = stance },
} };

/// W 弧扫 (hit 0.25): low coiled crouch then high scything outer leg arc.
pub const w: Clip = .{ .hit = 0.25, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .io, .p = .{ .hip = .{ 0, -0.24, 0 }, .hip_r = .{ 0, 0, -0.42 }, .spine = .{ -0.22, 0, -0.34 }, .chest = .{ -0.20, 0, -0.42 }, .foot_r = .{ -0.10, 0.20, 0.34 } } },
    .{ .t = 0.25, .e = .in, .p = .{ .hip = .{ 0.04, -0.14, 0 }, .hip_r = .{ -0.28, 0, 0.58 }, .spine = .{ 0.16, 0, 0.42 }, .chest = .{ 0.18, 0, 0.48 }, .foot_r = .{ 0.62, 0.58, 0.24 }, .hand_r = .{ -0.20, -0.20, 0.36 } } },
    .{ .t = 0.64, .e = .io, .p = stance },
} };

/// E 悬索 (hit 0.08): firing grapple cable toward wall.
pub const e: Clip = .{ .hit = 0.08, .blend_in = 0.03, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.08, .e = .in, .p = .{ .chest = .{ -0.06, 0, 0.24 }, .hand_r = .{ 0.56, 0.20, -0.04 }, .weapon = .{ -1.2, 0, 0 }, .hand_l = .{ 0.10, -0.30, -0.24 } } },
    .{ .t = 0.40, .e = .io, .p = stance },
} };

/// R 月牢 (hit 0): airborne inverted dive into moon cage.
pub const r: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ 0.06, 0.26, 0 }, .hip_r = .{ -0.24, 0, 0.30 }, .spine = .{ -0.18, 0, 0 }, .hand_r = .{ 0.24, 0.32, 0.36 }, .hand_l = .{ 0.24, 0.32, -0.36 }, .foot_r = .{ 0.20, 0.48, 0.20 }, .foot_l = .{ -0.10, 0.36, -0.20 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.56, .e = .io, .p = stance },
} };

pub const perch: rig.Pose = .{ .hip = .{ -0.10, -0.34, 0 }, .hip_r = .{ 0.12, 0, 0 }, .spine = .{ -0.28, 0, 0.06 }, .chest = .{ -0.24, 0, 0.10 }, .head = .{ 0.52, 0, -0.10 }, .hand_r = .{ 0.32, -0.16, 0.20 }, .weapon = .{ -1.4, 0.2, 0.2 }, .hand_l = .{ 0.26, -0.28, -0.16 }, .foot_r = .{ -0.22, 0.12, 0.14 }, .foot_l = .{ -0.02, 0.10, -0.14 }, .toe = .{ 0.4, 0.3, 0 } };
pub const dash: rig.Pose = .{ .hip = .{ 0.14, -0.10, 0 }, .hip_r = .{ -0.34, 0, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.30, 0, -0.10 }, .head = .{ 0.68, 0, 0.10 }, .hand_r = .{ -0.24, -0.28, 0.26 }, .weapon = .{ 1.9, 0.2, 0.2 }, .hand_l = .{ -0.24, -0.28, -0.26 }, .foot_r = .{ 0.52, 0.32, 0.12 }, .foot_l = .{ -0.36, 0.28, -0.12 }, .toe = .{ -0.8, -0.5, 0 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.5, .p = .{ .chest = .{ -0.02, 0, 0.24 }, .head = .{ 0.06, 0, -0.30 }, .foot_r = .{ 0.18, 0.12, 0.20 } } },
    .{ .t = 1.2, .p = stance },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .hip = .{ -0.04, -0.08, 0 }, .spine = .{ 0.20, 0, -0.12 }, .chest = .{ 0.20, 0, -0.12 } } },
    .{ .t = 0.52, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{ .stance = stance, .attack_a = &attack_a, .attack_b = &attack_b, .casts = casts, .fidget = &fidget, .death = &death, .dash = dash, .perch = perch, .lean = 0.16 };

comptime {
    const def = data.hero(.cord);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
