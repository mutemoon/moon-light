//! 砺 key poses: 沉重缺口处刑巨斧，外圈回旋蓄势与高跃力劈断坯。
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0, -0.05, 0 },
    .spine = .{ 0.04, 0, -0.04 },
    .chest = .{ 0.06, 0, -0.08 },
    .head = .{ 0.02, 0.02, 0.06 },
    .hand_r = .{ 0.18, -0.34, 0.24 },
    .weapon = .{ -1.05, 0.12, -0.24 },
    .hand_l = .{ 0.24, -0.30, -0.14 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.04, -0.10, 0.04 }, .spine = .{ -0.06, 0, -0.34 }, .chest = .{ -0.06, 0, -0.44 }, .hand_r = .{ -0.12, -0.26, 0.36 }, .weapon = .{ -1.4, 0.3, -0.6 }, .hand_l = .{ 0.24, -0.22, 0.06 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.06, -0.03 }, .spine = .{ 0.06, 0, 0.38 }, .chest = .{ 0.10, 0, 0.48 }, .hand_r = .{ 0.44, 0.06, -0.24 }, .weapon = .{ -0.3, 0.2, 1.0 }, .hand_l = .{ 0.28, -0.06, -0.22 } } },
    .{ .t = 0.66, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .io, .p = .{ .spine = .{ 0.16, 0, 0 }, .chest = .{ 0.20, 0, 0.08 }, .hand_r = .{ 0.20, 0.48, 0.12 }, .weapon = .{ -2.1, 0, 0 }, .hand_l = .{ 0.20, 0.44, -0.06 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.16, 0 }, .spine = .{ -0.26, 0, 0 }, .chest = .{ -0.26, 0, -0.10 }, .hand_r = .{ 0.46, -0.30, 0.06 }, .weapon = .{ 0.85, 0, 0 }, .hand_l = .{ 0.42, -0.32, -0.04 } } },
    .{ .t = 0.68, .e = .io, .p = stance },
} };

/// Q 旋斧 (hit 0.55): deep windup coil, then crushing 360 horizontal axe sweep.
pub const q: Clip = .{ .hit = 0.55, .blend_in = 0.06, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.44, .e = .io, .p = .{ .hip = .{ -0.06, -0.14, 0 }, .hip_r = .{ 0, 0, -0.45 }, .spine = .{ -0.12, 0, -0.42 }, .chest = .{ -0.10, 0, -0.58 }, .head = .{ 0.14, 0, 0.54 }, .hand_r = .{ -0.22, -0.24, 0.40 }, .weapon = .{ -1.5, 0.2, -1.2 }, .hand_l = .{ 0.20, -0.26, 0.16 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.55, .e = .in, .p = .{ .hip = .{ 0.04, -0.14, 0 }, .hip_r = .{ 0, 0, 0.60 }, .spine = .{ -0.08, 0, 0.48 }, .chest = .{ -0.06, 0, 0.66 }, .head = .{ 0.12, 0, -0.60 }, .hand_r = .{ 0.42, -0.10, -0.38 }, .weapon = .{ -1.6, 0.0, 1.8 }, .hand_l = .{ 0.30, -0.16, -0.30 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.90, .e = .io, .p = stance },
} };

/// W 沉劈 (hit 0): instant forward-reaching extended axe slam.
pub const w: Clip = .{ .hit = 0, .blend_in = 0.03, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ 0.10, -0.18, 0 }, .spine = .{ -0.28, 0, 0 }, .chest = .{ -0.26, 0, -0.10 }, .hand_r = .{ 0.56, -0.26, 0.06 }, .weapon = .{ 1.15, 0, 0 }, .hand_l = .{ 0.48, -0.28, -0.04 } } },
    .{ .t = 0.46, .e = .io, .p = stance },
} };

/// E 拽斧 (hit 0.24): wide lateral axe hook dragging targets backward.
pub const e: Clip = .{ .hit = 0.24, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .io, .p = .{ .hip = .{ 0.06, -0.10, 0 }, .chest = .{ -0.14, 0, -0.34 }, .hand_r = .{ 0.50, 0.04, 0.18 }, .weapon = .{ -1.5, 0.2, 0.4 }, .hand_l = .{ 0.42, 0.02, -0.18 } } },
    .{ .t = 0.24, .e = .in, .p = .{ .hip = .{ -0.10, -0.12, 0 }, .spine = .{ 0.18, 0, 0.30 }, .chest = .{ 0.20, 0, 0.40 }, .hand_r = .{ -0.02, -0.16, 0.32 }, .weapon = .{ -1.2, 0.1, -0.5 }, .hand_l = .{ -0.04, -0.18, -0.26 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

/// R 断坯 (hit 0.35): dramatic high-leaping two-handed executioner guillotine chop.
pub const r: Clip = .{ .hit = 0.35, .blend_in = 0.04, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.26, .e = .io, .p = .{ .hip = .{ 0, 0.24, 0 }, .spine = .{ 0.26, 0, 0 }, .chest = .{ 0.30, 0, 0 }, .head = .{ -0.28, 0, 0 }, .hand_r = .{ 0.16, 0.58, 0.12 }, .weapon = .{ -2.3, 0, 0 }, .hand_l = .{ 0.18, 0.54, -0.06 }, .foot_r = .{ -0.10, 0.32, 0.16 }, .foot_l = .{ 0.14, 0.36, -0.16 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.35, .e = .in, .p = .{ .hip = .{ 0.12, -0.24, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.36, 0, 0 }, .head = .{ 0.38, 0, 0 }, .hand_r = .{ 0.48, -0.40, 0.06 }, .weapon = .{ 1.35, 0, 0 }, .hand_l = .{ 0.44, -0.40, -0.04 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.80, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.10, -0.14, 0 }, .spine = .{ -0.30, 0, 0 }, .chest = .{ -0.26, 0, -0.10 }, .hand_r = .{ -0.06, -0.30, 0.30 }, .weapon = .{ -1.8, 0.1, 0 }, .hand_l = .{ 0.32, -0.22, -0.20 } };
pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.5, .p = .{ .chest = .{ 0.08, 0, -0.22 }, .hand_r = .{ 0.22, -0.24, 0.26 }, .weapon = .{ -0.4, 0.1, 0 } } },
    .{ .t = 1.2, .p = stance },
} };
pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .spine = .{ 0.26, 0, -0.12 }, .chest = .{ 0.26, 0, -0.12 } } },
    .{ .t = 0.55, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{ .stance = stance, .attack_a = &attack_a, .attack_b = &attack_b, .casts = casts, .fidget = &fidget, .death = &death, .dash = dash, .lean = 0.12 };

comptime {
    const def = data.hero(.grit);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
