//! 玄 key poses: 幽靛重铁窑杵沉重砸击、魔爪拖拽与单手封窑领域。
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0, -0.04, 0 },
    .spine = .{ 0.02, 0, -0.04 },
    .chest = .{ 0.02, 0, -0.08 },
    .head = .{ 0.02, 0, 0.08 },
    .hand_r = .{ 0.22, -0.28, 0.22 },
    .weapon = .{ -0.35, 0.1, -0.1 },
    .hand_l = .{ 0.16, -0.38, -0.18 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .io, .p = .{ .chest = .{ -0.04, 0, -0.40 }, .hand_r = .{ -0.10, -0.24, 0.34 }, .weapon = .{ -1.3, 0.2, -0.6 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.06, 0 }, .chest = .{ 0.10, 0, 0.44 }, .hand_r = .{ 0.46, 0.02, -0.20 }, .weapon = .{ -0.4, 0.2, 0.9 } } },
    .{ .t = 0.66, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .spine = .{ 0.18, 0, 0 }, .chest = .{ 0.20, 0, 0.10 }, .hand_r = .{ 0.20, 0.44, 0.14 }, .weapon = .{ -1.9, 0, 0 }, .hand_l = .{ 0.20, 0.40, -0.08 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.14, 0 }, .spine = .{ -0.26, 0, 0 }, .chest = .{ -0.24, 0, -0.10 }, .hand_r = .{ 0.48, -0.32, 0.06 }, .weapon = .{ 1.1, 0, 0 }, .hand_l = .{ 0.42, -0.34, -0.04 } } },
    .{ .t = 0.68, .e = .io, .p = stance },
} };

/// Q 重杵 (hit 0.45): heavy overhead two-handed iron mace smash.
pub const q: Clip = .{ .hit = 0.45, .blend_in = 0.05, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.34, .e = .io, .p = .{ .hip = .{ -0.04, 0.02, 0 }, .spine = .{ 0.24, 0, 0 }, .chest = .{ 0.28, 0, 0 }, .head = .{ -0.22, 0, 0 }, .hand_r = .{ 0.16, 0.56, 0.12 }, .weapon = .{ -2.1, 0, 0 }, .hand_l = .{ 0.18, 0.52, -0.06 } } },
    .{ .t = 0.45, .e = .in, .p = .{ .hip = .{ 0.12, -0.22, 0 }, .spine = .{ -0.36, 0, 0 }, .chest = .{ -0.34, 0, 0 }, .head = .{ 0.34, 0, 0 }, .hand_r = .{ 0.50, -0.40, 0.04 }, .weapon = .{ 1.45, 0, 0 }, .hand_l = .{ 0.46, -0.40, -0.04 } } },
    .{ .t = 0.85, .e = .io, .p = stance },
} };

/// W 凝壳 (hit 0): braced dark-kiln shell fortification.
pub const w: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .chest = .{ 0.08, 0, 0 }, .hand_r = .{ 0.24, -0.10, 0.28 }, .weapon = .{ 0.0, 0, 0 }, .hand_l = .{ 0.30, 0.04, -0.20 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.60, .e = .io, .p = stance },
} };

/// E 烟爪 (hit 0.35): extended left gauntlet yank backward.
pub const e: Clip = .{ .hit = 0.35, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.24, .e = .io, .p = .{ .chest = .{ -0.06, 0, -0.34 }, .hand_l = .{ 0.56, 0.08, -0.06 }, .hand_r = .{ 0.06, -0.34, 0.30 }, .weapon = .{ -0.4, 0.2, 0 } } },
    .{ .t = 0.35, .e = .in, .p = .{ .hip = .{ -0.08, -0.10, 0 }, .chest = .{ 0.12, 0, 0.36 }, .hand_l = .{ -0.06, -0.18, -0.26 }, .hand_r = .{ 0.26, -0.26, 0.20 } } },
    .{ .t = 0.68, .e = .io, .p = stance },
} };

/// R 封窑 (hit 0.38): pointing downward decreeing the sealed death kiln realm.
pub const r: Clip = .{ .hit = 0.38, .blend_in = 0.04, .blend_out = 0.25, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.26, .e = .io, .p = .{ .chest = .{ 0.14, 0, 0.14 }, .hand_r = .{ 0.22, 0.34, 0.20 }, .weapon = .{ 0.0, 0, 0 }, .hand_l = .{ 0.44, 0.24, -0.12 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.38, .e = .in, .p = .{ .hip = .{ 0.06, -0.14, 0 }, .chest = .{ -0.12, 0, -0.16 }, .hand_r = .{ 0.34, -0.38, 0.18 }, .weapon = .{ 2.95, 0, 0 }, .hand_l = .{ 0.56, -0.12, -0.08 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.85, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.08, -0.12, 0 }, .spine = .{ -0.22, 0, 0 }, .chest = .{ -0.20, 0, -0.10 }, .hand_r = .{ 0.02, -0.32, 0.28 }, .weapon = .{ -0.9, 0.1, 0 }, .hand_l = .{ 0.30, -0.24, -0.20 } };
pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.55, .p = .{ .chest = .{ 0.06, 0, -0.18 }, .hand_r = .{ 0.24, -0.36, 0.20 }, .weapon = .{ 3.05, 0, 0 } } },
    .{ .t = 1.25, .p = stance },
} };
pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.20, .e = .out, .p = .{ .spine = .{ 0.24, 0, -0.12 }, .chest = .{ 0.24, 0, -0.12 } } },
    .{ .t = 0.58, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{ .stance = stance, .attack_a = &attack_a, .attack_b = &attack_b, .casts = casts, .fidget = &fidget, .death = &death, .dash = dash, .lean = 0.08 };

comptime {
    const def = data.hero(.soot);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
