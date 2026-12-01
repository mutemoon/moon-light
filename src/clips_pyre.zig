//! 炽 key poses. Timing and intent: docs/heroes.md#pyre. Seconds; `hit` must equal the ability's windup (checked below).
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

/// Heavy two-handed demonic greatsword stance: blade resting sloped back, dominant shoulder forward.
const stance: rig.Pose = .{
    .hip = .{ 0, -0.05, 0 },
    .spine = .{ 0.04, 0, -0.05 },
    .chest = .{ 0.06, 0, -0.10 },
    .head = .{ 0.04, 0.02, 0.08 },
    .hand_r = .{ 0.20, -0.34, 0.22 },
    .weapon = .{ -0.95, 0.15, -0.20 },
    .hand_l = .{ 0.22, -0.32, -0.16 },
};

/// Heavy sweeping cleave from low right to high left.
pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .io, .p = .{ .hip = .{ -0.04, -0.10, 0.04 }, .hip_r = .{ 0, 0, -0.38 }, .spine = .{ -0.06, 0, -0.34 }, .chest = .{ -0.06, 0, -0.45 }, .head = .{ 0.08, 0, 0.50 }, .hand_r = .{ -0.14, -0.26, 0.36 }, .weapon = .{ -1.4, 0.4, -0.7 }, .hand_l = .{ 0.26, -0.22, 0.10 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.06, -0.03 }, .hip_r = .{ -0.06, 0, 0.40 }, .spine = .{ 0.08, 0, 0.36 }, .chest = .{ 0.12, 0, 0.50 }, .head = .{ 0.04, 0, -0.50 }, .hand_r = .{ 0.44, 0.08, -0.24 }, .weapon = .{ -0.2, 0.2, 1.0 }, .hand_l = .{ 0.30, -0.06, -0.22 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.08, -0.05, -0.04 }, .hip_r = .{ -0.06, 0, 0.46 }, .spine = .{ 0.10, 0, 0.38 }, .chest = .{ 0.14, 0, 0.54 }, .head = .{ 0.02, 0, -0.56 }, .hand_r = .{ 0.32, 0.14, -0.38 }, .weapon = .{ 0.2, 0.2, 1.3 }, .hand_l = .{ 0.18, -0.14, -0.28 } } },
    .{ .t = 0.68, .e = .io, .p = stance },
} };

/// Overhead vertical slam of the greatsword.
pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.03, -0.04, 0 }, .spine = .{ 0.18, 0, 0 }, .chest = .{ 0.22, 0, 0.10 }, .head = .{ -0.20, 0, 0 }, .hand_r = .{ 0.18, 0.52, 0.12 }, .weapon = .{ -2.1, 0, 0 }, .hand_l = .{ 0.18, 0.48, -0.06 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.09, -0.16, 0 }, .spine = .{ -0.26, 0, 0 }, .chest = .{ -0.28, 0, -0.12 }, .head = .{ 0.28, 0, 0.10 }, .hand_r = .{ 0.46, -0.30, 0.06 }, .weapon = .{ 0.75, 0, 0 }, .hand_l = .{ 0.42, -0.32, -0.04 }, .foot_r = .{ -0.22, 0.10, 0.16 }, .foot_l = .{ 0.26, 0.10, -0.16 } } },
    .{ .t = 0.36, .e = .out, .p = .{ .hip = .{ 0.08, -0.16, 0 }, .spine = .{ -0.24, 0, 0 }, .chest = .{ -0.26, 0, -0.14 }, .head = .{ 0.24, 0, 0.12 }, .hand_r = .{ 0.42, -0.36, 0.08 }, .weapon = .{ 0.95, 0, 0 }, .hand_l = .{ 0.38, -0.36, -0.02 } } },
    .{ .t = 0.72, .e = .io, .p = stance },
} };

/// Q 裂斩: high two-handed windup then crushing downward smash.
pub const q: Clip = .{ .hit = 0.35, .blend_in = 0.05, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.28, .e = .io, .p = .{ .hip = .{ -0.04, 0.02, 0.02 }, .hip_r = .{ 0.06, 0, -0.20 }, .spine = .{ 0.24, 0, -0.14 }, .chest = .{ 0.28, 0, -0.20 }, .head = .{ -0.24, 0, 0.16 }, .hand_r = .{ 0.16, 0.56, 0.18 }, .weapon = .{ -2.2, 0.1, -0.2 }, .hand_l = .{ 0.20, 0.50, -0.06 }, .foot_l = .{ 0.16, 0.18, -0.15 } } },
    .{ .t = 0.35, .e = .in, .p = .{ .hip = .{ 0.12, -0.22, -0.02 }, .hip_r = .{ -0.06, 0, 0.24 }, .spine = .{ -0.34, 0, 0.20 }, .chest = .{ -0.32, 0, 0.28 }, .head = .{ 0.32, 0, -0.22 }, .hand_r = .{ 0.48, -0.38, 0.06 }, .weapon = .{ 1.15, 0, 0.2 }, .hand_l = .{ 0.44, -0.38, -0.04 }, .foot_r = .{ -0.24, 0.10, 0.18 }, .foot_l = .{ 0.30, 0.10, -0.18 }, .toe = .{ -0.3, 0, 0 } } },
    .{ .t = 0.52, .e = .out, .p = .{ .hip = .{ 0.10, -0.20, -0.02 }, .spine = .{ -0.28, 0, 0.18 }, .chest = .{ -0.28, 0, 0.24 }, .hand_r = .{ 0.44, -0.40, 0.08 }, .weapon = .{ 1.25, 0, 0.2 }, .hand_l = .{ 0.40, -0.40, -0.04 } } },
    .{ .t = 0.85, .e = .io, .p = stance },
} };

/// W 缚链: left hand whips forward firing the crimson chain while sword braces right.
pub const w: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.15, .e = .out, .p = .{ .hip = .{ -0.02, -0.10, 0 }, .spine = .{ -0.06, 0, -0.28 }, .chest = .{ -0.06, 0, -0.38 }, .head = .{ 0.10, 0, 0.36 }, .hand_l = .{ -0.14, 0.08, -0.32 }, .hand_r = .{ 0.12, -0.32, 0.28 }, .weapon = .{ -1.2, 0.1, -0.4 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.12, 0 }, .spine = .{ -0.14, 0, 0.26 }, .chest = .{ -0.12, 0, 0.38 }, .head = .{ 0.12, 0, -0.34 }, .hand_l = .{ 0.54, 0.10, -0.08 }, .hand_r = .{ 0.04, -0.36, 0.32 }, .weapon = .{ -1.4, 0.1, -0.5 } } },
    .{ .t = 0.52, .e = .io, .p = stance },
} };

/// E 掠步: instant low forward lunge.
pub const e: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.14, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ 0.12, -0.22, 0 }, .spine = .{ -0.34, 0, 0 }, .chest = .{ -0.28, 0, -0.14 }, .head = .{ 0.42, 0, 0.12 }, .hand_r = .{ 0.08, -0.32, 0.32 }, .weapon = .{ -1.7, 0.2, -0.2 }, .hand_l = .{ 0.38, -0.22, -0.20 } } },
    .{ .t = 0.36, .e = .io, .p = stance },
} };

/// R 焚躯: chest throws open and blade slams down into flame.
pub const r: Clip = .{ .hit = 0, .blend_in = 0.03, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ 0, -0.02, 0 }, .spine = .{ 0.22, 0, 0 }, .chest = .{ 0.28, 0, 0 }, .head = .{ -0.34, 0, 0 }, .hand_r = .{ -0.08, 0.14, 0.44 }, .weapon = .{ -1.5, -0.2, 0.5 }, .hand_l = .{ -0.06, 0.12, -0.44 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.45, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{
    .hip = .{ 0.12, -0.18, 0 },
    .spine = .{ -0.36, 0, 0 },
    .chest = .{ -0.30, 0, -0.10 },
    .head = .{ 0.50, 0, 0.10 },
    .hand_r = .{ -0.10, -0.30, 0.30 },
    .weapon = .{ -1.8, 0.15, -0.15 },
    .hand_l = .{ 0.34, -0.24, -0.22 },
    .foot_r = .{ -0.34, 0.22, 0.12 },
    .foot_l = .{ 0.24, 0.16, -0.12 },
};

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.5, .p = .{ .hip = .{ 0.02, -0.08, 0 }, .spine = .{ 0.06, 0, -0.18 }, .chest = .{ 0.08, 0, -0.26 }, .head = .{ 0.02, 0, 0.35 }, .hand_r = .{ 0.24, -0.26, 0.24 }, .weapon = .{ -0.6, 0.2, 0.1 }, .hand_l = .{ 0.24, -0.28, -0.18 } } },
    .{ .t = 1.2, .p = stance },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .hip = .{ -0.06, -0.06, 0 }, .spine = .{ 0.26, 0, -0.14 }, .chest = .{ 0.26, 0, -0.14 }, .head = .{ -0.40, 0, 0.2 }, .hand_r = .{ 0.06, -0.20, 0.34 }, .weapon = .{ -1.2, 0.4, 0 }, .hand_l = .{ 0.06, -0.22, -0.34 } } },
    .{ .t = 0.55, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .weapon = .{ -1.6, 0.2, 0 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.62, 0, 0 }, .chest = .{ -0.52, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .weapon = .{ -1.6, 0.2, 0 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{ .stance = stance, .attack_a = &attack_a, .attack_b = &attack_b, .casts = casts, .fidget = &fidget, .death = &death, .dash = dash, .lean = 0.16 };

comptime {
    const def = data.hero(.pyre);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
