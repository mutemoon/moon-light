//! 甄 key poses: 鎏金细剑点刺决斗步法、精准招架与四鉴优雅剑礼。
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0, -0.05, 0 },
    .hip_r = .{ 0, 0, 0.26 },
    .spine = .{ -0.04, 0, -0.14 },
    .chest = .{ -0.02, 0, -0.22 },
    .head = .{ 0.04, 0, 0.24 },
    .hand_r = .{ 0.34, -0.16, 0.04 },
    .weapon = .{ -1.55, 0, 0.12 },
    .hand_l = .{ -0.12, -0.14, -0.28 },
    .foot_r = .{ -0.16, 0.10, 0.16 },
    .foot_l = .{ 0.20, 0.10, -0.14 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.04, -0.08, 0 }, .chest = .{ -0.02, 0, -0.44 }, .head = .{ 0.06, 0, 0.44 }, .hand_r = .{ 0.06, -0.14, 0.16 }, .weapon = .{ -1.58, 0, 0.25 }, .hand_l = .{ -0.18, -0.08, -0.32 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.12, -0.12, 0 }, .spine = .{ -0.12, 0, 0.18 }, .chest = .{ -0.08, 0, 0.30 }, .head = .{ 0.10, 0, -0.28 }, .hand_r = .{ 0.62, -0.02, -0.06 }, .weapon = .{ -1.57, 0, 0.0 }, .hand_l = .{ -0.22, -0.12, -0.36 }, .foot_l = .{ 0.30, 0.10, -0.14 } } },
    .{ .t = 0.56, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.02, -0.06, 0 }, .chest = .{ -0.02, 0, 0.20 }, .hand_r = .{ 0.16, -0.24, -0.18 }, .weapon = .{ -1.2, 0.2, 0.8 }, .hand_l = .{ -0.14, -0.10, -0.30 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .chest = .{ 0.06, 0, -0.34 }, .head = .{ 0.04, 0, 0.34 }, .hand_r = .{ 0.52, 0.10, 0.16 }, .weapon = .{ -0.95, 0, -0.3 }, .hand_l = .{ -0.20, -0.12, -0.34 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

/// Q 点刺 (hit 0.10): needle-fast fencer lunge.
pub const q: Clip = .{ .hit = 0.10, .blend_in = 0.03, .blend_out = 0.15, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .in, .p = .{ .hip = .{ 0.14, -0.16, 0 }, .spine = .{ -0.18, 0, 0.16 }, .chest = .{ -0.14, 0, 0.26 }, .head = .{ 0.16, 0, -0.26 }, .hand_r = .{ 0.66, -0.04, -0.04 }, .weapon = .{ -1.57, 0, 0 }, .hand_l = .{ -0.28, -0.02, -0.34 }, .foot_r = .{ -0.28, 0.10, 0.16 }, .foot_l = .{ 0.34, 0.10, -0.14 } } },
    .{ .t = 0.42, .e = .io, .p = stance },
} };

/// W 卸势 (hit 0): crisp horizontal guard brace then counter-rip.
pub const w: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .out, .p = .{ .hip = .{ -0.04, -0.12, 0 }, .chest = .{ 0.04, 0, -0.12 }, .hand_r = .{ 0.36, 0.14, -0.12 }, .weapon = .{ 0.0, 0.0, 1.50 }, .hand_l = .{ 0.28, -0.06, 0.02 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.55, .e = .io, .p = stance },
} };

/// E 连刺 (hit 0): instant balanced readiness step.
pub const e: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.14, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .out, .p = .{ .hip = .{ 0.08, -0.10, 0 }, .chest = .{ -0.06, 0, -0.36 }, .hand_r = .{ 0.56, 0.02, 0.08 }, .weapon = .{ -1.57, 0, 0.1 } } },
    .{ .t = 0.34, .e = .io, .p = stance },
} };

/// R 四鉴 (hit 0.12): formal vertical rapier salute then sweeping vital sweep.
pub const r: Clip = .{ .hit = 0.12, .blend_in = 0.03, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.08, .e = .io, .p = .{ .chest = .{ 0.08, 0, 0 }, .hand_r = .{ 0.38, 0.20, 0.04 }, .weapon = .{ 0.0, 0, 0 }, .hand_l = .{ -0.16, -0.04, -0.30 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.12, .e = .in, .p = .{ .hip = .{ 0.10, -0.10, 0 }, .chest = .{ -0.06, 0, 0.42 }, .hand_r = .{ 0.54, 0.04, -0.20 }, .weapon = .{ -1.55, 0, 0.8 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.12, -0.14, 0 }, .spine = .{ -0.26, 0, 0.12 }, .chest = .{ -0.20, 0, 0.20 }, .head = .{ 0.32, 0, -0.20 }, .hand_r = .{ 0.64, -0.04, -0.06 }, .weapon = .{ -1.57, 0, 0 }, .hand_l = .{ -0.26, -0.04, -0.32 }, .foot_r = .{ -0.34, 0.22, 0.12 }, .foot_l = .{ 0.28, 0.14, -0.12 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.5, .p = .{ .chest = .{ 0.04, 0, -0.28 }, .head = .{ 0.06, 0, 0.30 }, .hand_r = .{ 0.36, 0.14, 0.02 }, .weapon = .{ 0.05, 0, 0 }, .hand_l = .{ -0.14, -0.10, -0.30 } } },
    .{ .t = 1.2, .p = stance },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .hip = .{ -0.04, -0.08, 0 }, .spine = .{ 0.20, 0, -0.10 }, .chest = .{ 0.20, 0, -0.12 }, .hand_r = .{ 0.14, -0.22, 0.32 }, .weapon = .{ -1.2, 0.3, 0 }, .hand_l = .{ 0.04, -0.22, -0.34 } } },
    .{ .t = 0.52, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .weapon = .{ -1.6, 0.2, 0 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .weapon = .{ -1.6, 0.2, 0 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{ .stance = stance, .attack_a = &attack_a, .attack_b = &attack_b, .casts = casts, .fidget = &fidget, .death = &death, .dash = dash, .lean = 0.08 };

comptime {
    const def = data.hero(.glint);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
