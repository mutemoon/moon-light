//! 翎 key poses: 瓷羽双刃舞姿，含背悬六片瓷羽（shell0..5）伴叠层舒展的灵动节拍。
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0, -0.05, 0 },
    .spine = .{ -0.02, 0, 0.06 },
    .chest = .{ 0.02, 0, 0.10 },
    .head = .{ 0.04, 0.05, -0.10 },
    .hand_r = .{ 0.28, -0.24, 0.22 },
    .weapon = .{ -1.3, 0.15, -0.3 },
    .hand_l = .{ 0.20, -0.26, -0.24 },
    .shield = .{ 2.1, -0.15, 0.3 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .chest = .{ -0.02, 0, -0.36 }, .hand_r = .{ 0.02, -0.22, 0.34 }, .weapon = .{ -1.4, 0.2, -0.7 }, .hand_l = .{ 0.24, -0.18, 0.02 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.06, 0 }, .chest = .{ 0.04, 0, 0.42 }, .hand_r = .{ 0.44, -0.04, -0.24 }, .weapon = .{ -0.6, 0.2, 0.9 }, .hand_l = .{ 0.02, -0.30, -0.32 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .chest = .{ -0.02, 0, 0.34 }, .hand_l = .{ 0.04, -0.22, -0.36 }, .shield = .{ -1.4, -0.2, 0.7 }, .hand_r = .{ 0.20, -0.22, 0.12 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.06, 0 }, .chest = .{ 0.04, 0, -0.40 }, .hand_l = .{ 0.44, -0.04, 0.22 }, .shield = .{ -0.7, -0.2, -0.9 }, .hand_r = .{ 0.04, -0.30, 0.32 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

/// Q 掠瓷 (hit 0.10): swift dancing lunge slashing out with twin feather-daggers.
pub const q: Clip = .{ .hit = 0.10, .blend_in = 0.03, .blend_out = 0.14, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .in, .p = .{ .hip = .{ 0.12, -0.14, 0 }, .spine = .{ -0.22, 0, 0.16 }, .chest = .{ -0.16, 0, 0.28 }, .hand_r = .{ 0.48, -0.14, 0.26 }, .weapon = .{ 2.3, 0.1, -0.2 }, .hand_l = .{ -0.14, -0.24, -0.36 }, .shield = .{ 2.0, -0.1, 0.3 } } },
    .{ .t = 0.44, .e = .io, .p = stance },
} };

/// W 敛屏 (hit 0): arms cross defensively over chest as porcelain plumes gather close.
pub const w: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ 0, -0.10, 0 }, .chest = .{ -0.06, 0, 0 }, .hand_r = .{ 0.34, 0.02, -0.12 }, .weapon = .{ 0.1, 0, 0.4 }, .hand_l = .{ 0.34, 0.02, 0.12 }, .shield = .{ 0.1, 0, -0.4 }, .fx = .{ 1, 0, 0.6 } } },
    .{ .t = 0.65, .e = .io, .p = stance },
} };

/// E 双引 (hit 0.08): arms fling wide to launch dual porcelain feathers outward.
pub const e: Clip = .{ .hit = 0.08, .blend_in = 0.03, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.08, .e = .in, .p = .{ .chest = .{ 0.08, 0, 0 }, .hand_r = .{ 0.34, 0.02, 0.42 }, .weapon = .{ -1.4, 0, -0.5 }, .hand_l = .{ 0.34, 0.02, -0.42 }, .shield = .{ -1.4, 0, 0.5 } } },
    .{ .t = 0.44, .e = .io, .p = stance },
} };

/// R 千片阵 (hit 0.22): airborne dancer spread unfolding the porcelain storm.
pub const r: Clip = .{ .hit = 0.22, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ 0, 0.06, 0 }, .spine = .{ 0.14, 0, -0.14 }, .chest = .{ 0.18, 0, -0.20 }, .hand_r = .{ 0.24, 0.28, 0.24 }, .weapon = .{ -0.4, 0, 0 }, .hand_l = .{ 0.24, 0.28, -0.24 }, .shield = .{ -0.4, 0, 0 }, .fx = .{ 1, 0, 1 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, 0.14, 0 }, .spine = .{ -0.10, 0, 0.18 }, .chest = .{ 0.04, 0, 0.24 }, .hand_r = .{ 0.52, 0.06, 0.42 }, .weapon = .{ -1.5, 0, -0.4 }, .hand_l = .{ 0.36, 0.10, -0.44 }, .shield = .{ -1.5, 0, 0.4 }, .fx = .{ 1, 0, 1 } } },
    .{ .t = 0.72, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.10, -0.12, 0 }, .spine = .{ -0.28, 0, 0 }, .chest = .{ -0.22, 0, 0.12 }, .head = .{ 0.36, 0, -0.12 }, .hand_r = .{ -0.18, -0.28, 0.34 }, .weapon = .{ 2.1, 0.1, 0.2 }, .hand_l = .{ -0.18, -0.28, -0.34 }, .shield = .{ 2.1, -0.1, -0.2 }, .foot_r = .{ -0.32, 0.22, 0.12 }, .foot_l = .{ 0.20, 0.16, -0.12 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.5, .p = .{ .chest = .{ 0.06, 0, 0.28 }, .head = .{ 0.04, 0, -0.30 }, .hand_r = .{ 0.24, 0.16, 0.32 }, .weapon = .{ -0.3, 0, -0.2 }, .hand_l = .{ 0.28, -0.16, -0.20 } } },
    .{ .t = 1.2, .p = stance },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .hip = .{ -0.04, -0.08, 0 }, .spine = .{ 0.20, 0, 0.12 }, .chest = .{ 0.20, 0, 0.12 }, .hand_r = .{ 0.08, -0.20, 0.34 }, .hand_l = .{ 0.08, -0.20, -0.34 } } },
    .{ .t = 0.52, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{ .stance = stance, .attack_a = &attack_a, .attack_b = &attack_b, .casts = casts, .fidget = &fidget, .death = &death, .dash = dash, .lean = 0.10 };

comptime {
    const def = data.hero(.plume);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
