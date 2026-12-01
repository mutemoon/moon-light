//! 缺 key poses: 折断悬浮符文阔剑，敏捷斜斩与旋身连斩。
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0.01, -0.06, 0 },
    .spine = .{ -0.04, 0, -0.05 },
    .chest = .{ -0.03, 0, -0.08 },
    .head = .{ 0.06, 0.04, 0.08 },
    .hand_r = .{ 0.28, -0.34, 0.16 },
    .weapon = .{ -1.15, 0.12, -0.15 },
    .hand_l = .{ 0.12, -0.40, -0.18 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.03, -0.10, 0.03 }, .spine = .{ -0.06, 0, -0.34 }, .chest = .{ -0.06, 0, -0.44 }, .head = .{ 0.08, 0, 0.45 }, .hand_r = .{ -0.10, -0.30, 0.34 }, .weapon = .{ -1.4, 0.3, -0.6 }, .hand_l = .{ 0.28, -0.24, 0.05 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.06, -0.02 }, .spine = .{ 0.04, 0, 0.36 }, .chest = .{ 0.08, 0, 0.48 }, .head = .{ 0.04, 0, -0.46 }, .hand_r = .{ 0.44, 0.06, -0.22 }, .weapon = .{ -0.3, 0.2, 1.0 }, .hand_l = .{ 0.02, -0.34, -0.22 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.07, -0.05, -0.03 }, .chest = .{ 0.10, 0, 0.52 }, .hand_r = .{ 0.26, 0.12, -0.36 }, .weapon = .{ 0.1, 0.2, 1.3 }, .hand_l = .{ -0.04, -0.34, -0.22 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.02, -0.08, -0.02 }, .chest = .{ 0.02, 0, 0.42 }, .head = .{ 0.08, 0, -0.38 }, .hand_r = .{ 0.12, -0.06, -0.28 }, .weapon = .{ -1.2, 0.2, 1.2 }, .hand_l = .{ 0.26, -0.30, -0.10 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.09, -0.12, 0.02 }, .spine = .{ -0.14, 0, -0.32 }, .chest = .{ -0.10, 0, -0.44 }, .head = .{ 0.16, 0, 0.44 }, .hand_r = .{ 0.38, -0.26, 0.34 }, .weapon = .{ -1.5, 0.1, -0.9 }, .hand_l = .{ 0.08, -0.40, -0.24 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.08, -0.10, 0.03 }, .chest = .{ -0.10, 0, -0.48 }, .hand_r = .{ 0.20, -0.32, 0.40 }, .weapon = .{ -1.8, 0.1, -1.3 } } },
    .{ .t = 0.64, .e = .io, .p = stance },
} };

/// Q 折舞 (hit 0.18): snappy dashing slash.
pub const q: Clip = .{ .hit = 0.18, .blend_in = 0.04, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .io, .p = .{ .hip = .{ -0.03, -0.14, 0.03 }, .spine = .{ -0.14, 0, -0.38 }, .chest = .{ -0.14, 0, -0.50 }, .hand_r = .{ -0.08, -0.22, 0.36 }, .weapon = .{ -1.4, 0.3, -0.8 }, .hand_l = .{ 0.30, -0.22, 0.04 } } },
    .{ .t = 0.18, .e = .in, .p = .{ .hip = .{ 0.10, -0.10, -0.02 }, .spine = .{ -0.08, 0, 0.42 }, .chest = .{ -0.04, 0, 0.56 }, .hand_r = .{ 0.46, 0.02, -0.28 }, .weapon = .{ -0.2, 0.1, 1.2 }, .hand_l = .{ -0.06, -0.34, -0.26 } } },
    .{ .t = 0.50, .e = .io, .p = stance },
} };

/// W 震鸣 (hit 0.25): sword lifted high then planted upright into the stone to burst shockwave.
pub const w: Clip = .{ .hit = 0.25, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .io, .p = .{ .hip = .{ 0, 0.02, 0 }, .spine = .{ 0.18, 0, 0 }, .chest = .{ 0.22, 0, 0 }, .head = .{ -0.20, 0, 0 }, .hand_r = .{ 0.20, 0.46, 0.10 }, .weapon = .{ -0.15, 0, 0 }, .hand_l = .{ 0.20, 0.42, -0.08 } } },
    .{ .t = 0.25, .e = .in, .p = .{ .hip = .{ 0.06, -0.20, 0 }, .spine = .{ -0.28, 0, 0 }, .chest = .{ -0.26, 0, 0 }, .head = .{ 0.26, 0, 0 }, .hand_r = .{ 0.38, -0.44, 0.06 }, .weapon = .{ 3.05, 0, 0 }, .hand_l = .{ 0.34, -0.42, -0.06 }, .foot_r = .{ -0.20, 0.10, 0.20 }, .foot_l = .{ 0.24, 0.10, -0.20 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

/// E 釉步 (hit 0): instant shielded step dash.
pub const e: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.15, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.11, .e = .out, .p = .{ .hip = .{ 0.10, -0.16, 0 }, .spine = .{ -0.26, 0, 0 }, .chest = .{ -0.22, 0, -0.16 }, .head = .{ 0.30, 0, 0.14 }, .hand_r = .{ -0.06, -0.34, 0.32 }, .weapon = .{ -1.8, 0.2, -0.2 }, .hand_l = .{ 0.42, -0.08, -0.12 } } },
    .{ .t = 0.36, .e = .io, .p = stance },
} };

/// R 续刃 (hit 0.25): blade raised skyward as jade spirit reforges its missing half.
pub const r: Clip = .{ .hit = 0.25, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .io, .p = .{ .hip = .{ -0.02, -0.06, 0 }, .spine = .{ 0.12, 0, -0.12 }, .chest = .{ 0.16, 0, -0.18 }, .head = .{ -0.14, 0, 0.12 }, .hand_r = .{ 0.22, 0.44, 0.14 }, .weapon = .{ 0.05, 0, 0 }, .hand_l = .{ 0.32, 0.02, -0.12 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.25, .e = .in, .p = .{ .hip = .{ 0.06, -0.10, 0 }, .spine = .{ -0.12, 0, 0.22 }, .chest = .{ -0.08, 0, 0.30 }, .hand_r = .{ 0.48, -0.10, -0.14 }, .weapon = .{ -1.55, 0.1, 0.4 }, .hand_l = .{ -0.06, -0.32, -0.26 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.68, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.10, -0.16, 0 }, .spine = .{ -0.34, 0, 0 }, .chest = .{ -0.28, 0, -0.12 }, .head = .{ 0.45, 0, 0.12 }, .hand_r = .{ -0.18, -0.32, 0.30 }, .weapon = .{ -1.8, 0.2, 0 }, .hand_l = .{ 0.32, -0.22, -0.20 }, .foot_r = .{ -0.32, 0.22, 0.12 }, .foot_l = .{ 0.22, 0.16, -0.12 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.45, .p = .{ .hip = .{ 0.01, -0.06, 0 }, .chest = .{ 0.02, 0, -0.22 }, .head = .{ 0.04, 0, 0.24 }, .hand_r = .{ 0.34, -0.10, 0.10 }, .weapon = .{ -0.4, 0.2, 0.2 }, .hand_l = .{ 0.26, -0.18, -0.10 } } },
    .{ .t = 1.15, .p = stance },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ -0.04, -0.06, 0 }, .spine = .{ 0.24, 0, -0.12 }, .chest = .{ 0.24, 0, -0.12 }, .hand_r = .{ 0.08, -0.20, 0.34 }, .weapon = .{ -1.2, 0.4, 0 }, .hand_l = .{ 0.06, -0.22, -0.34 } } },
    .{ .t = 0.50, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .weapon = .{ -1.6, 0.2, 0 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .weapon = .{ -1.6, 0.2, 0 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{ .stance = stance, .attack_a = &attack_a, .attack_b = &attack_b, .casts = casts, .fidget = &fidget, .death = &death, .dash = dash, .lean = 0.14 };

comptime {
    const def = data.hero(.shard);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
