//! 魁 key poses: 巨型陶金双拳套，重拳出击、蓄力轰劲真伤与双臂夹撞抱摔。
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0, -0.06, 0 },
    .hip_r = .{ 0, 0, 0.18 },
    .spine = .{ -0.04, 0, -0.10 },
    .chest = .{ -0.02, 0, -0.16 },
    .head = .{ 0.08, 0.02, 0.14 },
    .hand_r = .{ 0.34, -0.08, 0.18 },
    .weapon = .{ -0.75, 0.1, 0.1 },
    .hand_l = .{ 0.42, -0.04, -0.16 },
    .shield = .{ -0.75, -0.1, -0.1 },
    .foot_r = .{ -0.16, 0.10, 0.20 },
    .foot_l = .{ 0.20, 0.10, -0.20 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .io, .p = .{ .chest = .{ -0.04, 0, 0.32 }, .hand_l = .{ 0.08, -0.08, -0.26 }, .shield = .{ -1.5, 0, 0 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .chest = .{ -0.06, 0, -0.38 }, .head = .{ 0.08, 0, 0.36 }, .hand_l = .{ 0.62, 0.02, 0.04 }, .shield = .{ -1.55, 0, 0 }, .hand_r = .{ 0.16, -0.12, 0.22 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .io, .p = .{ .chest = .{ -0.02, 0, -0.38 }, .hand_r = .{ 0.02, -0.12, 0.32 }, .weapon = .{ -1.5, 0, 0 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.10, -0.10, 0 }, .spine = .{ -0.06, 0, 0.36 }, .chest = .{ -0.08, 0, 0.46 }, .head = .{ 0.08, 0, -0.44 }, .hand_r = .{ 0.64, 0.06, -0.08 }, .weapon = .{ -1.55, 0, 0.1 }, .hand_l = .{ 0.14, -0.14, -0.24 } } },
    .{ .t = 0.60, .e = .io, .p = stance },
} };

/// Q 连拳 (hit 0): crisp stepping 1-2 flurry start.
pub const q: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .chest = .{ -0.06, 0, 0.34 }, .hand_r = .{ 0.60, 0.04, -0.04 }, .weapon = .{ -1.55, 0, 0 }, .hand_l = .{ 0.24, -0.04, -0.22 }, .shield = .{ -1.2, 0, 0 } } },
    .{ .t = 0.42, .e = .io, .p = stance },
} };

/// W 轰劲 (hit 0.25): braced torso twist loading right gauntlet, then explosive center haymaker.
pub const w: Clip = .{ .hit = 0.25, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .io, .p = .{ .hip = .{ -0.04, -0.14, 0 }, .hip_r = .{ 0, 0, -0.34 }, .spine = .{ -0.10, 0, -0.32 }, .chest = .{ -0.08, 0, -0.46 }, .hand_r = .{ -0.14, -0.10, 0.38 }, .weapon = .{ -1.55, 0, -0.4 }, .hand_l = .{ 0.48, 0.0, -0.04 }, .shield = .{ -1.55, 0, 0 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.25, .e = .in, .p = .{ .hip = .{ 0.12, -0.12, 0 }, .hip_r = .{ 0, 0, 0.42 }, .spine = .{ -0.06, 0, 0.34 }, .chest = .{ -0.06, 0, 0.50 }, .head = .{ 0.08, 0, -0.46 }, .hand_r = .{ 0.68, 0.02, -0.06 }, .weapon = .{ -1.57, 0, 0 }, .hand_l = .{ 0.04, -0.18, -0.32 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.70, .e = .io, .p = stance },
} };

/// E 夹撞 (hit 0.22): arms fling wide forward then slam together violently at center.
pub const e: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .chest = .{ 0.04, 0, 0 }, .hand_r = .{ 0.32, 0.04, 0.44 }, .weapon = .{ -1.4, 0, -0.6 }, .hand_l = .{ 0.32, 0.04, -0.44 }, .shield = .{ -1.4, 0, 0.6 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .chest = .{ -0.14, 0, 0 }, .hand_r = .{ 0.54, -0.02, -0.04 }, .weapon = .{ -1.55, 0, 0.3 }, .hand_l = .{ 0.54, -0.02, 0.04 }, .shield = .{ -1.55, 0, -0.3 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

/// R 抱砸 (hit 0.15): leaping grapple slam crashing fists into the arena floor.
pub const r: Clip = .{ .hit = 0.15, .blend_in = 0.03, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .io, .p = .{ .hip = .{ 0, 0.28, 0 }, .spine = .{ 0.24, 0, 0 }, .chest = .{ 0.26, 0, 0 }, .hand_r = .{ 0.30, 0.34, 0.22 }, .weapon = .{ -0.6, 0, 0 }, .hand_l = .{ 0.30, 0.34, -0.22 }, .shield = .{ -0.6, 0, 0 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.15, .e = .in, .p = .{ .hip = .{ 0.12, -0.26, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.34, 0, 0 }, .hand_r = .{ 0.52, -0.42, 0.10 }, .weapon = .{ -2.9, 0, 0 }, .hand_l = .{ 0.52, -0.42, -0.10 }, .shield = .{ -2.9, 0, 0 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.72, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.12, -0.14, 0 }, .spine = .{ -0.30, 0, 0 }, .chest = .{ -0.24, 0, 0 }, .hand_r = .{ 0.42, -0.06, 0.24 }, .weapon = .{ -1.4, 0, 0 }, .hand_l = .{ 0.42, -0.06, -0.24 }, .shield = .{ -1.4, 0, 0 } };
pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.45, .p = .{ .chest = .{ 0.04, 0, 0 }, .hand_r = .{ 0.46, 0.04, 0.04 }, .weapon = .{ -1.3, 0, 0 }, .hand_l = .{ 0.46, 0.04, -0.04 }, .shield = .{ -1.3, 0, 0 } } },
    .{ .t = 1.15, .p = stance },
} };
pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .spine = .{ 0.24, 0, -0.12 }, .chest = .{ 0.24, 0, -0.12 } } },
    .{ .t = 0.55, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{ .stance = stance, .attack_a = &attack_a, .attack_b = &attack_b, .casts = casts, .fidget = &fidget, .death = &death, .dash = dash, .lean = 0.14 };

comptime {
    const def = data.hero(.brawl);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
