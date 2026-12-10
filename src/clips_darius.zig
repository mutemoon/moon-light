//! 砺 key poses: 沉重缺口处刑巨斧，外圈回旋蓄势、拖拽重劈与高跃力劈断坯。
//! Weapon space: rz=0 up, rz=-pi/2 forward, rz=+pi/2 back, rz=pi down. Keep stance & gait.weapon positive to avoid slerp flips.
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0, -0.05, 0 },
    .spine = .{ 0.04, 0, -0.04 },
    .chest = .{ 0.06, 0, -0.08 },
    .head = .{ 0.02, 0.02, 0.06 },
    .hand_r = .{ 0.16, -0.34, 0.24 },
    .weapon = .{ 1.75, 0.18, -0.24 },
    .hand_l = .{ 0.24, -0.30, -0.14 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ -0.04, -0.10, 0.04 }, .spine = .{ -0.06, 0, -0.34 }, .chest = .{ -0.06, 0, -0.44 }, .head = .{ 0.06, 0, 0.44 }, .hand_r = .{ -0.14, -0.26, 0.36 }, .weapon = .{ 1.55, 0.30, -0.60 }, .hand_l = .{ 0.24, -0.22, 0.06 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.05, -0.11, 0.04 }, .spine = .{ -0.06, 0, -0.36 }, .chest = .{ -0.06, 0, -0.46 }, .head = .{ 0.06, 0, 0.46 }, .hand_r = .{ -0.16, -0.26, 0.38 }, .weapon = .{ 1.58, 0.30, -0.64 }, .hand_l = .{ 0.24, -0.22, 0.08 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.08, -0.03 }, .spine = .{ -0.04, 0, 0.38 }, .chest = .{ 0.02, 0, 0.48 }, .head = .{ 0.04, 0, -0.46 }, .hand_r = .{ 0.44, -0.12, -0.24 }, .weapon = .{ -1.55, 0.15, 1.00 }, .hand_l = .{ 0.28, -0.16, -0.22 }, .foot_l = .{ 0.28, 0.10, -0.18 }, .foot_r = .{ -0.20, 0.10, 0.18 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.07, -0.07, -0.04 }, .chest = .{ 0.04, 0, 0.52 }, .hand_r = .{ 0.28, -0.10, -0.36 }, .weapon = .{ -1.50, 0.15, 1.45 }, .hand_l = .{ 0.18, -0.22, -0.26 } } },
    .{ .t = 0.66, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .spine = .{ 0.16, 0, 0 }, .chest = .{ 0.20, 0, 0.08 }, .head = .{ -0.18, 0, 0 }, .hand_r = .{ 0.10, 0.42, 0.12 }, .weapon = .{ 0.80, -0.08, 0 }, .hand_l = .{ 0.12, 0.38, -0.06 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .spine = .{ 0.18, 0, 0 }, .chest = .{ 0.22, 0, 0.08 }, .head = .{ -0.20, 0, 0 }, .hand_r = .{ 0.08, 0.44, 0.12 }, .weapon = .{ 0.85, -0.08, 0 }, .hand_l = .{ 0.10, 0.40, -0.06 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.09, -0.18, 0 }, .spine = .{ -0.28, 0, 0 }, .chest = .{ -0.28, 0, -0.10 }, .head = .{ 0.26, 0, 0.08 }, .hand_r = .{ 0.46, -0.32, 0.06 }, .weapon = .{ -2.05, 0, 0.05 }, .hand_l = .{ 0.42, -0.34, -0.04 }, .foot_l = .{ 0.26, 0.10, -0.16 }, .foot_r = .{ -0.20, 0.10, 0.16 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.08, -0.16, 0 }, .spine = .{ -0.24, 0, 0 }, .chest = .{ -0.24, 0, -0.10 }, .hand_r = .{ 0.42, -0.36, 0.06 }, .weapon = .{ -2.20, 0, 0.05 } } },
    .{ .t = 0.68, .e = .io, .p = stance },
} };

/// Q 旋斧 (hit 0.55): deep windup coil while moving, then crushing 360 horizontal axe spin.
pub const q: Clip = .{ .hit = 0.55, .blend_in = 0.06, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.36, .e = .out, .p = .{ .hip = .{ -0.06, -0.14, 0 }, .hip_r = .{ 0, 0, -0.44 }, .spine = .{ -0.12, 0, -0.40 }, .chest = .{ -0.10, 0, -0.54 }, .head = .{ 0.14, 0, 0.50 }, .hand_r = .{ -0.20, -0.22, 0.38 }, .weapon = .{ 1.62, 0.25, -1.05 }, .hand_l = .{ 0.20, -0.24, 0.14 }, .fx = .{ 0.8, 0, 0 } } },
    .{ .t = 0.45, .e = .io, .p = .{ .hip = .{ -0.07, -0.15, 0 }, .hip_r = .{ 0, 0, -0.48 }, .spine = .{ -0.12, 0, -0.44 }, .chest = .{ -0.10, 0, -0.58 }, .head = .{ 0.14, 0, 0.56 }, .hand_r = .{ -0.22, -0.24, 0.40 }, .weapon = .{ 1.65, 0.25, -1.10 }, .hand_l = .{ 0.20, -0.26, 0.16 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 0.55, .e = .in, .p = .{ .hip = .{ 0.06, -0.14, 0 }, .hip_r = .{ 0, 0, 0.65 }, .spine = .{ -0.08, 0, 0.50 }, .chest = .{ -0.06, 0, 0.68 }, .head = .{ 0.12, 0, -0.62 }, .hand_r = .{ 0.42, -0.12, -0.36 }, .weapon = .{ -1.58, 0.0, 1.85 }, .hand_l = .{ 0.30, -0.18, -0.28 }, .fx = .{ 1.8, 0, 0 } } },
    .{ .t = 0.72, .e = .out, .p = .{ .hip = .{ 0.04, -0.12, 0 }, .hip_r = .{ 0, 0, 0.70 }, .chest = .{ -0.04, 0, 0.72 }, .hand_r = .{ 0.24, -0.14, -0.42 }, .weapon = .{ -1.62, 0, 2.25 } } },
    .{ .t = 0.94, .e = .io, .p = stance },
} };

/// W 沉劈 (hit 0): instant heavy forward-downward crippling slam.
pub const w: Clip = .{ .hit = 0, .blend_in = 0.03, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.11, .e = .snap, .p = .{ .hip = .{ 0.10, -0.18, 0 }, .spine = .{ -0.28, 0, 0 }, .chest = .{ -0.26, 0, -0.10 }, .hand_r = .{ 0.56, -0.28, 0.06 }, .weapon = .{ -2.05, 0, 0.08 }, .hand_l = .{ 0.48, -0.30, -0.04 }, .foot_l = .{ 0.30, 0.10, -0.16 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 0.22, .e = .out, .p = .{ .hip = .{ 0.09, -0.16, 0 }, .spine = .{ -0.24, 0, 0 }, .hand_r = .{ 0.50, -0.30, 0.06 }, .weapon = .{ -2.15, 0, 0.08 } } },
    .{ .t = 0.48, .e = .io, .p = stance },
} };

/// E 拽斧 (hit 0.24): horizontal axe reach forward then violent backward hook yank.
pub const e: Clip = .{ .hit = 0.24, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ 0.06, -0.10, 0 }, .chest = .{ -0.14, 0, -0.32 }, .hand_r = .{ 0.50, 0.02, 0.16 }, .weapon = .{ -1.55, 0.20, 0.40 }, .hand_l = .{ 0.40, 0.0, -0.16 } } },
    .{ .t = 0.17, .e = .io, .p = .{ .hip = .{ 0.07, -0.10, 0 }, .chest = .{ -0.14, 0, -0.36 }, .hand_r = .{ 0.52, 0.02, 0.16 }, .weapon = .{ -1.55, 0.20, 0.45 }, .hand_l = .{ 0.42, 0.0, -0.18 } } },
    .{ .t = 0.24, .e = .in, .p = .{ .hip = .{ -0.12, -0.14, 0 }, .spine = .{ 0.20, 0, 0.34 }, .chest = .{ 0.22, 0, 0.42 }, .hand_r = .{ -0.06, -0.16, 0.34 }, .weapon = .{ 1.45, 0.15, -0.55 }, .hand_l = .{ -0.06, -0.18, -0.26 }, .foot_r = .{ -0.24, 0.10, 0.18 } } },
    .{ .t = 0.60, .e = .io, .p = stance },
} };

/// R 断坯 (hit 0.35): dramatic high-leaping executioner guillotine chop.
pub const r: Clip = .{ .hit = 0.35, .blend_in = 0.04, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.08, .e = .out, .p = .{ .hip = .{ -0.04, -0.20, 0 }, .spine = .{ -0.18, 0, 0 }, .weapon = .{ 1.75, 0.15, -0.20 } } },
    .{ .t = 0.20, .e = .out, .p = .{ .hip = .{ 0, 0.34, 0 }, .spine = .{ 0.26, 0, 0 }, .chest = .{ 0.30, 0, 0 }, .head = .{ -0.24, 0, 0 }, .hand_r = .{ 0.08, 0.52, 0.12 }, .weapon = .{ 0.90, -0.08, 0 }, .hand_l = .{ 0.10, 0.46, -0.06 }, .foot_r = .{ -0.14, 0.40, 0.18 }, .foot_l = .{ 0.16, 0.42, -0.18 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 0.27, .e = .io, .p = .{ .hip = .{ 0, 0.38, 0 }, .spine = .{ 0.30, 0, 0 }, .chest = .{ 0.34, 0, 0 }, .head = .{ -0.28, 0, 0 }, .hand_r = .{ 0.06, 0.56, 0.12 }, .weapon = .{ 0.98, -0.08, 0 }, .hand_l = .{ 0.08, 0.50, -0.06 }, .foot_r = .{ -0.14, 0.44, 0.18 }, .foot_l = .{ 0.16, 0.46, -0.18 }, .fx = .{ 1.8, 0, 0 } } },
    .{ .t = 0.35, .e = .in, .p = .{ .hip = .{ 0.14, -0.28, 0 }, .spine = .{ -0.40, 0, 0 }, .chest = .{ -0.38, 0, 0 }, .head = .{ 0.38, 0, 0 }, .hand_r = .{ 0.50, -0.40, 0.04 }, .weapon = .{ -2.25, 0, 0.06 }, .hand_l = .{ 0.46, -0.40, -0.04 }, .foot_r = .{ -0.26, 0.10, 0.20 }, .foot_l = .{ 0.30, 0.10, -0.20 }, .fx = .{ 2.2, 0, 0 } } },
    .{ .t = 0.54, .e = .out, .p = .{ .hip = .{ 0.12, -0.24, 0 }, .spine = .{ -0.34, 0, 0 }, .chest = .{ -0.32, 0, 0 }, .hand_r = .{ 0.46, -0.40, 0.04 }, .weapon = .{ -2.30, 0, 0.06 } } },
    .{ .t = 0.86, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.10, -0.14, 0 }, .spine = .{ -0.30, 0, 0 }, .chest = .{ -0.26, 0, -0.10 }, .hand_r = .{ -0.06, -0.30, 0.30 }, .weapon = .{ 1.95, 0.20, -0.22 }, .hand_l = .{ 0.32, -0.22, -0.20 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.65, .e = .io, .p = .{ .chest = .{ 0.08, 0, -0.22 }, .head = .{ 0.02, 0, 0.30 }, .hand_r = .{ 0.16, 0.06, 0.26 }, .weapon = .{ 1.25, 0.24, -0.15 } } },
    .{ .t = 1.45, .e = .io, .p = .{ .chest = .{ 0.06, 0, 0.14 }, .head = .{ 0.02, 0, -0.24 }, .hand_r = .{ 0.18, -0.10, 0.24 }, .weapon = .{ 1.45, 0.22, -0.20 } } },
    .{ .t = 2.20, .e = .io, .p = stance },
} };

/// Looping recall: executioner axe planted upright on ground, slow heavy chest heave.
const recall_base: rig.Pose = .{
    .hip = .{ 0, -0.10, 0 },
    .spine = .{ -0.04, 0, 0 },
    .chest = .{ -0.04, 0, 0 },
    .head = .{ 0.14, 0, 0 },
    .hand_r = .{ 0.30, -0.24, 0.06 },
    .weapon = .{ 3.12, 0, 0 },
    .hand_l = .{ 0.28, -0.26, -0.06 },
};
pub const recall: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.25, .keys = &.{
    .{ .t = 0, .p = recall_base },
    .{ .t = 1.2, .e = .io, .p = .{ .hip = .{ 0, -0.07, 0 }, .spine = .{ 0.06, 0, 0 }, .chest = .{ 0.10, 0, 0 }, .head = .{ -0.06, 0, 0 }, .hand_r = .{ 0.30, -0.21, 0.06 }, .weapon = .{ 3.12, 0, 0 }, .hand_l = .{ 0.28, -0.23, -0.06 }, .fx = .{ 1.1, 0, 0 } } },
    .{ .t = 2.4, .e = .io, .p = recall_base },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .spine = .{ 0.26, 0, -0.12 }, .chest = .{ 0.26, 0, -0.12 } } },
    .{ .t = 0.55, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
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
    .lean = 0.12,
    .weapon_tip = .{ 0.24, 0.82, 0 },
    .gait = .{ .stride_k = 1.20, .stance = 0.58, .width = 1.2, .lift = 0.9, .drop = 1.6, .sway = 0.7, .torso_pitch = -0.10, .torso_roll = 0.9, .hand_r = .{ 0.14, -0.36, 0.24 }, .hand_l = .{ 0.24, -0.34, -0.06 }, .weapon = .{ 2.05, 0.20, -0.28 } },
};

comptime {
    const def = data.hero(.darius);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
