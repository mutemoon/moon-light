//! 玄 key poses: 幽靛重铁窑杵沉重砸击、魔爪拖拽与单手封窑领域。
//! Keep stance.weapon & gait.weapon on positive side to avoid slow-walk slerp flips; downward slam uses negative rz.
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0, -0.04, 0 },
    .spine = .{ 0.02, 0, -0.04 },
    .chest = .{ 0.02, 0, -0.08 },
    .head = .{ 0.02, 0, 0.08 },
    .hand_r = .{ 0.16, -0.28, 0.24 },
    .weapon = .{ 2.05, 0.12, -0.15 },
    .hand_l = .{ 0.16, -0.38, -0.18 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .chest = .{ -0.04, 0, -0.38 }, .hand_r = .{ -0.10, -0.24, 0.34 }, .weapon = .{ 1.55, 0.22, -0.60 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .chest = .{ -0.04, 0, -0.40 }, .hand_r = .{ -0.12, -0.24, 0.36 }, .weapon = .{ 1.58, 0.22, -0.64 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.06, 0 }, .chest = .{ 0.06, 0, 0.44 }, .hand_r = .{ 0.46, -0.10, -0.20 }, .weapon = .{ -1.52, 0.15, 0.95 }, .foot_l = .{ 0.26, 0.10, -0.18 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.07, -0.05, 0 }, .chest = .{ 0.06, 0, 0.48 }, .hand_r = .{ 0.30, -0.08, -0.32 }, .weapon = .{ -1.48, 0.15, 1.35 } } },
    .{ .t = 0.66, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .spine = .{ 0.16, 0, 0 }, .chest = .{ 0.20, 0, 0.10 }, .hand_r = .{ 0.10, 0.42, 0.14 }, .weapon = .{ 0.82, -0.08, 0 }, .hand_l = .{ 0.12, 0.38, -0.08 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .spine = .{ 0.18, 0, 0 }, .chest = .{ 0.22, 0, 0.10 }, .hand_r = .{ 0.08, 0.44, 0.14 }, .weapon = .{ 0.86, -0.08, 0 }, .hand_l = .{ 0.10, 0.40, -0.08 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.09, -0.16, 0 }, .spine = .{ -0.26, 0, 0 }, .chest = .{ -0.24, 0, -0.10 }, .hand_r = .{ 0.48, -0.32, 0.06 }, .weapon = .{ -2.05, 0, 0.05 }, .hand_l = .{ 0.42, -0.34, -0.04 }, .foot_l = .{ 0.26, 0.10, -0.16 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.08, -0.14, 0 }, .hand_r = .{ 0.44, -0.36, 0.06 }, .weapon = .{ -2.20, 0, 0.05 } } },
    .{ .t = 0.68, .e = .io, .p = stance },
} };

/// Q 重杵 (hit 0.45): towering overhead two-handed iron mace smash.
pub const q: Clip = .{ .hit = 0.45, .blend_in = 0.05, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.28, .e = .out, .p = .{ .hip = .{ -0.04, 0.04, 0 }, .spine = .{ 0.24, 0, 0 }, .chest = .{ 0.28, 0, 0 }, .head = .{ -0.20, 0, 0 }, .hand_r = .{ 0.10, 0.50, 0.12 }, .weapon = .{ 0.86, -0.08, 0 }, .hand_l = .{ 0.12, 0.46, -0.06 }, .fx = .{ 0.8, 0, 0 } } },
    .{ .t = 0.36, .e = .io, .p = .{ .hip = .{ -0.04, 0.05, 0 }, .spine = .{ 0.26, 0, 0 }, .chest = .{ 0.30, 0, 0 }, .head = .{ -0.22, 0, 0 }, .hand_r = .{ 0.08, 0.54, 0.12 }, .weapon = .{ 0.92, -0.08, 0 }, .hand_l = .{ 0.10, 0.50, -0.06 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 0.45, .e = .in, .p = .{ .hip = .{ 0.14, -0.24, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.36, 0, 0 }, .head = .{ 0.34, 0, 0 }, .hand_r = .{ 0.50, -0.40, 0.04 }, .weapon = .{ -2.20, 0, 0.04 }, .hand_l = .{ 0.46, -0.40, -0.04 }, .foot_l = .{ 0.30, 0.10, -0.18 }, .foot_r = .{ -0.22, 0.10, 0.18 }, .fx = .{ 2.0, 0, 0 } } },
    .{ .t = 0.62, .e = .out, .p = .{ .hip = .{ 0.12, -0.22, 0 }, .spine = .{ -0.32, 0, 0 }, .chest = .{ -0.30, 0, 0 }, .hand_r = .{ 0.46, -0.40, 0.04 }, .weapon = .{ -2.25, 0, 0.04 } } },
    .{ .t = 0.88, .e = .io, .p = stance },
} };

/// W 凝壳 (hit 0): braced dark-kiln shell fortification.
pub const w: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ 0, -0.12, 0 }, .chest = .{ 0.08, 0, 0 }, .hand_r = .{ 0.26, -0.12, 0.26 }, .weapon = .{ 0.0, 0, 0 }, .hand_l = .{ 0.34, 0.04, -0.18 }, .fx = .{ 1.4, 0, 0 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

/// E 烟爪 (hit 0.35): extended left iron gauntlet thrust then violent backward yank.
pub const e: Clip = .{ .hit = 0.35, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.20, .e = .out, .p = .{ .chest = .{ -0.06, 0, -0.32 }, .hand_l = .{ 0.54, 0.08, -0.06 }, .hand_r = .{ 0.06, -0.34, 0.30 }, .weapon = .{ 1.85, 0.15, -0.20 } } },
    .{ .t = 0.26, .e = .io, .p = .{ .chest = .{ -0.06, 0, -0.36 }, .hand_l = .{ 0.58, 0.10, -0.06 }, .hand_r = .{ 0.04, -0.34, 0.32 }, .weapon = .{ 1.85, 0.15, -0.20 } } },
    .{ .t = 0.35, .e = .in, .p = .{ .hip = .{ -0.10, -0.12, 0 }, .chest = .{ 0.14, 0, 0.38 }, .hand_l = .{ -0.08, -0.18, -0.28 }, .hand_r = .{ 0.26, -0.26, 0.20 }, .foot_r = .{ -0.22, 0.10, 0.18 } } },
    .{ .t = 0.68, .e = .io, .p = stance },
} };

/// R 封窑 (hit 0.38): imperious gauntlet decree followed by planting iron mace into earth.
pub const r: Clip = .{ .hit = 0.38, .blend_in = 0.04, .blend_out = 0.25, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.22, .e = .out, .p = .{ .chest = .{ 0.14, 0, 0.14 }, .hand_r = .{ 0.22, 0.34, 0.20 }, .weapon = .{ 0.0, 0, 0 }, .hand_l = .{ 0.44, 0.24, -0.12 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.30, .e = .io, .p = .{ .chest = .{ 0.16, 0, 0.16 }, .hand_r = .{ 0.22, 0.38, 0.20 }, .weapon = .{ 0.0, 0, 0 }, .hand_l = .{ 0.48, 0.26, -0.10 }, .fx = .{ 1.5, 0, 0 } } },
    .{ .t = 0.38, .e = .in, .p = .{ .hip = .{ 0.06, -0.16, 0 }, .chest = .{ -0.12, 0, -0.16 }, .hand_r = .{ 0.34, -0.38, 0.18 }, .weapon = .{ 3.05, 0, 0 }, .hand_l = .{ 0.56, -0.12, -0.08 }, .fx = .{ 2.0, 0, 0 } } },
    .{ .t = 0.85, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.08, -0.12, 0 }, .spine = .{ -0.22, 0, 0 }, .chest = .{ -0.20, 0, -0.10 }, .hand_r = .{ 0.02, -0.32, 0.28 }, .weapon = .{ 2.00, 0.12, -0.15 }, .hand_l = .{ 0.30, -0.24, -0.20 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.65, .e = .io, .p = .{ .chest = .{ 0.06, 0, -0.18 }, .hand_r = .{ 0.24, -0.36, 0.20 }, .weapon = .{ 3.05, 0, 0 }, .fx = .{ 0.6, 0, 0 } } },
    .{ .t = 1.45, .e = .io, .p = .{ .chest = .{ 0.04, 0, 0.12 }, .hand_r = .{ 0.22, -0.32, 0.22 }, .weapon = .{ 2.55, 0.1, -0.1 } } },
    .{ .t = 2.20, .e = .io, .p = stance },
} };

/// Looping recall: mace planted upright, dark kiln breath rising around chest.
const recall_base: rig.Pose = .{
    .hip = .{ 0, -0.08, 0 },
    .spine = .{ -0.04, 0, 0 },
    .chest = .{ -0.04, 0, 0 },
    .head = .{ 0.12, 0, 0 },
    .hand_r = .{ 0.28, -0.34, 0.10 },
    .weapon = .{ 3.12, 0, 0 },
    .hand_l = .{ 0.30, -0.18, -0.14 },
};
pub const recall: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.25, .keys = &.{
    .{ .t = 0, .p = recall_base },
    .{ .t = 1.2, .e = .io, .p = .{ .hip = .{ 0, -0.05, 0 }, .spine = .{ 0.06, 0, 0 }, .chest = .{ 0.08, 0, 0 }, .head = .{ -0.06, 0, 0 }, .hand_r = .{ 0.28, -0.31, 0.10 }, .weapon = .{ 3.12, 0, 0 }, .hand_l = .{ 0.30, -0.14, -0.14 }, .fx = .{ 1.3, 0, 0 } } },
    .{ .t = 2.4, .e = .io, .p = recall_base },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.20, .e = .out, .p = .{ .spine = .{ 0.24, 0, -0.12 }, .chest = .{ 0.24, 0, -0.12 } } },
    .{ .t = 0.58, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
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
    .recall = &recall,
    .lean = 0.08,
    .weapon_tip = .{ 0, 1.14, 0 },
    .gait = .{ .stride_k = 1.20, .stance = 0.64, .width = 1.45, .lift = 0.7, .drop = 2.4, .sway = 1.6, .torso_pitch = -0.05, .torso_roll = 0.6, .hand_r = .{ 0.12, -0.34, 0.24 }, .hand_l = .{ 0.14, -0.38, -0.20 }, .weapon = .{ 2.35, 0.12, -0.15 } },
};

comptime {
    const def = data.hero(.mordekaiser);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
