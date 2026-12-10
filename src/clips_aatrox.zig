//! 亚托克斯 key poses. Timing and intent: docs/heroes.md#aatrox. Seconds; `hit` must equal the ability's windup (checked below).
//! Weapon space: rz=0 up, rz=-pi/2 forward, rz=+pi/2 back, rz=pi down. Keep stance & gait.weapon on positive side to avoid slerp flips.
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

/// Heavy two-handed demonic greatsword stance: blade sloped back behind right shoulder, dominant shoulder forward.
const stance: rig.Pose = .{
    .hip = .{ 0, -0.05, 0 },
    .spine = .{ 0.04, 0, -0.05 },
    .chest = .{ 0.06, 0, -0.10 },
    .head = .{ 0.04, 0.02, 0.08 },
    .hand_r = .{ 0.14, -0.34, 0.24 },
    .weapon = .{ 1.75, 0.20, -0.18 },
    .hand_l = .{ 0.22, -0.30, -0.14 },
};

/// Heavy sweeping horizontal cleave from low right across to high left.
pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.13, .e = .out, .p = .{ .hip = .{ -0.05, -0.11, 0.04 }, .hip_r = .{ 0, 0, -0.40 }, .spine = .{ -0.06, 0, -0.36 }, .chest = .{ -0.06, 0, -0.48 }, .head = .{ 0.08, 0, 0.50 }, .hand_r = .{ -0.16, -0.28, 0.36 }, .weapon = .{ 1.55, 0.35, -0.60 }, .hand_l = .{ 0.24, -0.22, 0.12 }, .foot_r = .{ -0.20, 0.10, 0.18 }, .foot_l = .{ 0.22, 0.10, -0.18 } } },
    .{ .t = 0.16, .e = .io, .p = .{ .hip = .{ -0.06, -0.12, 0.04 }, .hip_r = .{ 0, 0, -0.42 }, .spine = .{ -0.06, 0, -0.38 }, .chest = .{ -0.06, 0, -0.50 }, .head = .{ 0.08, 0, 0.52 }, .hand_r = .{ -0.18, -0.28, 0.38 }, .weapon = .{ 1.58, 0.35, -0.65 }, .hand_l = .{ 0.24, -0.22, 0.12 }, .foot_r = .{ -0.20, 0.10, 0.18 }, .foot_l = .{ 0.22, 0.10, -0.18 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.10, -0.10, -0.03 }, .hip_r = .{ -0.08, 0, 0.42 }, .spine = .{ -0.12, 0, 0.36 }, .chest = .{ -0.10, 0, 0.52 }, .head = .{ 0.12, 0, -0.50 }, .hand_r = .{ 0.46, -0.14, -0.20 }, .weapon = .{ -1.52, 0.15, 0.90 }, .hand_l = .{ 0.32, -0.18, -0.22 }, .foot_r = .{ -0.20, 0.10, 0.18 }, .foot_l = .{ 0.28, 0.10, -0.18 }, .toe = .{ -0.25, 0, 0 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.09, -0.09, -0.04 }, .hip_r = .{ -0.08, 0, 0.46 }, .spine = .{ -0.10, 0, 0.38 }, .chest = .{ -0.08, 0, 0.54 }, .head = .{ 0.10, 0, -0.56 }, .hand_r = .{ 0.32, -0.10, -0.36 }, .weapon = .{ -1.45, 0.15, 1.45 }, .hand_l = .{ 0.20, -0.22, -0.28 }, .foot_r = .{ -0.20, 0.10, 0.18 }, .foot_l = .{ 0.28, 0.10, -0.18 }, .toe = .{ -0.30, 0, 0 } } },
    .{ .t = 0.68, .e = .io, .p = stance },
} };

/// Overhead vertical slam of the greatsword.
pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.13, .e = .out, .p = .{ .hip = .{ -0.04, 0.00, 0 }, .spine = .{ 0.18, 0, 0 }, .chest = .{ 0.22, 0, 0.08 }, .head = .{ -0.20, 0, 0 }, .hand_r = .{ 0.08, 0.42, 0.12 }, .weapon = .{ 0.80, -0.10, 0 }, .hand_l = .{ 0.10, 0.38, -0.04 } } },
    .{ .t = 0.16, .e = .io, .p = .{ .hip = .{ -0.04, 0.01, 0 }, .spine = .{ 0.20, 0, 0 }, .chest = .{ 0.24, 0, 0.08 }, .head = .{ -0.22, 0, 0 }, .hand_r = .{ 0.06, 0.44, 0.12 }, .weapon = .{ 0.85, -0.10, 0 }, .hand_l = .{ 0.08, 0.40, -0.04 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.10, -0.18, 0 }, .spine = .{ -0.30, 0, 0 }, .chest = .{ -0.30, 0, -0.10 }, .head = .{ 0.30, 0, 0.08 }, .hand_r = .{ 0.46, -0.30, 0.06 }, .weapon = .{ -1.95, 0, 0.05 }, .hand_l = .{ 0.42, -0.32, -0.04 }, .foot_r = .{ -0.22, 0.10, 0.16 }, .foot_l = .{ 0.28, 0.10, -0.16 }, .toe = .{ -0.3, 0, 0 } } },
    .{ .t = 0.36, .e = .out, .p = .{ .hip = .{ 0.09, -0.17, 0 }, .spine = .{ -0.26, 0, 0 }, .chest = .{ -0.26, 0, -0.12 }, .head = .{ 0.26, 0, 0.10 }, .hand_r = .{ 0.42, -0.35, 0.06 }, .weapon = .{ -2.15, 0, 0.05 }, .hand_l = .{ 0.38, -0.36, -0.02 }, .foot_r = .{ -0.22, 0.10, 0.16 }, .foot_l = .{ 0.28, 0.10, -0.16 } } },
    .{ .t = 0.72, .e = .io, .p = stance },
} };

/// Q1 裂斩一段 (纵劈): high two-handed hoist, apex hold, then crushing forward downward earth-cleave.
pub const q: Clip = .{ .hit = 0.35, .blend_in = 0.05, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.22, .e = .out, .p = .{ .hip = .{ -0.06, 0.06, 0 }, .hip_r = .{ 0.06, 0, -0.16 }, .spine = .{ 0.26, 0, -0.12 }, .chest = .{ 0.30, 0, -0.18 }, .head = .{ -0.24, 0, 0.14 }, .hand_r = .{ 0.06, 0.50, 0.14 }, .weapon = .{ 0.78, -0.08, -0.12 }, .hand_l = .{ 0.08, 0.44, -0.06 }, .foot_l = .{ 0.16, 0.18, -0.16 } } },
    .{ .t = 0.28, .e = .io, .p = .{ .hip = .{ -0.07, 0.08, 0 }, .hip_r = .{ 0.08, 0, -0.18 }, .spine = .{ 0.28, 0, -0.14 }, .chest = .{ 0.32, 0, -0.20 }, .head = .{ -0.26, 0, 0.16 }, .hand_r = .{ 0.04, 0.52, 0.14 }, .weapon = .{ 0.92, -0.08, -0.14 }, .hand_l = .{ 0.06, 0.46, -0.06 }, .foot_l = .{ 0.16, 0.20, -0.16 }, .fx = .{ 1.1, 0, 0 } } },
    .{ .t = 0.35, .e = .in, .p = .{ .hip = .{ 0.14, -0.24, 0 }, .hip_r = .{ -0.08, 0, 0.22 }, .spine = .{ -0.36, 0, 0.16 }, .chest = .{ -0.34, 0, 0.22 }, .head = .{ 0.32, 0, -0.18 }, .hand_r = .{ 0.50, -0.36, 0.04 }, .weapon = .{ -2.05, 0, 0.08 }, .hand_l = .{ 0.44, -0.36, -0.04 }, .foot_r = .{ -0.26, 0.10, 0.18 }, .foot_l = .{ 0.32, 0.10, -0.18 }, .toe = .{ -0.35, 0, 0 }, .fx = .{ 1.8, 0, 0 } } },
    .{ .t = 0.50, .e = .out, .p = .{ .hip = .{ 0.12, -0.22, 0 }, .spine = .{ -0.30, 0, 0.14 }, .chest = .{ -0.28, 0, 0.20 }, .hand_r = .{ 0.46, -0.38, 0.04 }, .weapon = .{ -2.20, 0, 0.08 }, .hand_l = .{ 0.40, -0.38, -0.04 }, .foot_r = .{ -0.26, 0.10, 0.18 }, .foot_l = .{ 0.32, 0.10, -0.18 } } },
    .{ .t = 0.86, .e = .io, .p = stance },
} };

/// Q2 裂斩二段 (横扫): deep right coil then a huge wide diagonal sweep across the trapezoid front.
pub const q2: Clip = .{ .hit = 0.35, .blend_in = 0.05, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.21, .e = .out, .p = .{ .hip = .{ -0.08, -0.15, 0.06 }, .hip_r = .{ 0, 0, -0.48 }, .spine = .{ -0.10, 0, -0.36 }, .chest = .{ -0.08, 0.08, -0.48 }, .head = .{ 0.10, 0, 0.80 }, .hand_r = .{ -0.22, -0.22, 0.38 }, .weapon = .{ 1.56, 0.30, -0.70 }, .hand_l = .{ 0.16, -0.20, 0.16 }, .foot_r = .{ -0.22, 0.10, 0.20 }, .foot_l = .{ 0.24, 0.10, -0.18 }, .fx = .{ 0.8, 0, 0 } } },
    .{ .t = 0.28, .e = .io, .p = .{ .hip = .{ -0.08, -0.16, 0.06 }, .hip_r = .{ 0, 0, -0.52 }, .spine = .{ -0.10, 0, -0.38 }, .chest = .{ -0.08, 0.10, -0.52 }, .head = .{ 0.10, 0, 0.85 }, .hand_r = .{ -0.24, -0.22, 0.40 }, .weapon = .{ 1.60, 0.30, -0.75 }, .hand_l = .{ 0.16, -0.20, 0.18 }, .foot_r = .{ -0.22, 0.10, 0.20 }, .foot_l = .{ 0.24, 0.10, -0.18 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 0.35, .e = .in, .p = .{ .hip = .{ 0.12, -0.14, -0.04 }, .hip_r = .{ -0.08, 0, 0.50 }, .spine = .{ -0.18, 0, 0.38 }, .chest = .{ -0.14, 0, 0.54 }, .head = .{ 0.16, 0, -0.60 }, .hand_r = .{ 0.46, -0.12, -0.26 }, .weapon = .{ -1.55, 0.18, 1.05 }, .hand_l = .{ 0.34, -0.16, -0.24 }, .foot_r = .{ -0.24, 0.10, 0.20 }, .foot_l = .{ 0.30, 0.10, -0.20 }, .toe = .{ -0.3, 0, 0 }, .fx = .{ 2.0, 0, 0 } } },
    .{ .t = 0.50, .e = .out, .p = .{ .hip = .{ 0.10, -0.13, -0.04 }, .hip_r = .{ -0.08, 0, 0.56 }, .spine = .{ -0.14, 0, 0.40 }, .chest = .{ -0.12, 0, 0.56 }, .head = .{ 0.14, 0, -0.64 }, .hand_r = .{ 0.26, -0.10, -0.40 }, .weapon = .{ -1.60, 0.15, 1.65 }, .hand_l = .{ 0.18, -0.22, -0.32 }, .foot_r = .{ -0.24, 0.10, 0.20 }, .foot_l = .{ 0.30, 0.10, -0.20 } } },
    .{ .t = 0.86, .e = .io, .p = stance },
} };

/// Q3 裂斩三段 (翻身砸地): crouch spring into high airborne apex, then meteoric ground slam.
pub const q3: Clip = .{ .hit = 0.35, .blend_in = 0.04, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ -0.04, -0.24, 0 }, .spine = .{ -0.22, 0, 0 }, .chest = .{ -0.18, 0, -0.08 }, .hand_r = .{ 0.14, -0.28, 0.22 }, .weapon = .{ 1.80, 0.15, -0.20 }, .hand_l = .{ 0.20, -0.28, -0.14 } } },
    .{ .t = 0.27, .e = .io, .p = .{ .hip = .{ 0.04, 0.34, 0 }, .hip_r = .{ 0.16, 0, -0.16 }, .spine = .{ 0.34, 0, -0.12 }, .chest = .{ 0.38, 0, -0.16 }, .head = .{ -0.36, 0, 0.14 }, .hand_r = .{ 0.02, 0.54, 0.12 }, .weapon = .{ 1.05, -0.10, 0 }, .hand_l = .{ 0.06, 0.48, -0.06 }, .foot_r = .{ -0.24, 0.46, 0.18 }, .foot_l = .{ 0.14, 0.42, -0.18 }, .toe = .{ -0.5, -0.5, 0 }, .fx = .{ 1.8, 0, 0 } } },
    .{ .t = 0.35, .e = .in, .p = .{ .hip = .{ 0.16, -0.28, 0 }, .hip_r = .{ -0.16, 0, 0.12 }, .spine = .{ -0.44, 0, 0.12 }, .chest = .{ -0.42, 0, 0.16 }, .head = .{ 0.42, 0, -0.14 }, .hand_r = .{ 0.48, -0.42, 0.02 }, .weapon = .{ -2.25, 0, 0.06 }, .hand_l = .{ 0.44, -0.42, -0.06 }, .foot_r = .{ -0.28, 0.10, 0.22 }, .foot_l = .{ 0.32, 0.10, -0.22 }, .toe = .{ -0.4, 0, 0 }, .fx = .{ 2.4, 0, 0 } } },
    .{ .t = 0.54, .e = .out, .p = .{ .hip = .{ 0.14, -0.25, 0 }, .spine = .{ -0.38, 0, 0.10 }, .chest = .{ -0.36, 0, 0.14 }, .hand_r = .{ 0.44, -0.42, 0.02 }, .weapon = .{ -2.30, 0, 0.06 }, .hand_l = .{ 0.40, -0.42, -0.06 }, .foot_r = .{ -0.28, 0.10, 0.22 }, .foot_l = .{ 0.32, 0.10, -0.22 } } },
    .{ .t = 0.90, .e = .io, .p = stance },
} };

/// W 缚链: left hand coils back, whips forward firing the crimson chain while sword braces behind right shoulder.
pub const w: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.13, .e = .out, .p = .{ .hip = .{ -0.02, -0.10, 0 }, .spine = .{ -0.06, 0, -0.28 }, .chest = .{ -0.06, 0, -0.38 }, .head = .{ 0.10, 0, 0.36 }, .hand_l = .{ -0.14, 0.08, -0.34 }, .hand_r = .{ 0.12, -0.32, 0.28 }, .weapon = .{ 1.85, 0.20, -0.30 } } },
    .{ .t = 0.16, .e = .io, .p = .{ .hip = .{ -0.03, -0.11, 0 }, .spine = .{ -0.06, 0, -0.32 }, .chest = .{ -0.06, 0, -0.42 }, .head = .{ 0.10, 0, 0.40 }, .hand_l = .{ -0.16, 0.10, -0.36 }, .hand_r = .{ 0.12, -0.32, 0.28 }, .weapon = .{ 1.85, 0.20, -0.30 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.12, 0 }, .spine = .{ -0.14, 0, 0.28 }, .chest = .{ -0.12, 0, 0.40 }, .head = .{ 0.12, 0, -0.36 }, .hand_l = .{ 0.56, 0.08, -0.06 }, .hand_r = .{ 0.04, -0.36, 0.32 }, .weapon = .{ 1.90, 0.20, -0.36 }, .foot_l = .{ 0.26, 0.10, -0.16 }, .foot_r = .{ -0.18, 0.10, 0.16 } } },
    .{ .t = 0.54, .e = .io, .p = stance },
} };

/// E 掠步: instant low crimson forward lunge.
pub const e: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.10, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.05, .e = .out, .p = .{ .hip = .{ 0.12, -0.22, 0 }, .spine = .{ -0.34, 0, 0 }, .chest = .{ -0.28, 0, -0.14 }, .head = .{ 0.42, 0, 0.12 }, .hand_r = .{ 0.06, -0.32, 0.32 }, .weapon = .{ 1.95, 0.22, -0.22 }, .hand_l = .{ 0.38, -0.20, -0.18 }, .foot_r = .{ -0.34, 0.22, 0.12 }, .foot_l = .{ 0.24, 0.16, -0.12 } } },
    .{ .t = 0.13, .e = .io, .p = .{ .hip = .{ 0.10, -0.18, 0 }, .spine = .{ -0.28, 0, 0 }, .chest = .{ -0.22, 0, -0.12 }, .head = .{ 0.36, 0, 0.10 }, .hand_r = .{ 0.08, -0.32, 0.30 }, .weapon = .{ 1.90, 0.22, -0.22 }, .hand_l = .{ 0.34, -0.22, -0.18 } } },
    .{ .t = 0.26, .e = .io, .p = stance },
} };

/// R 焚躯: crouch coil then towering chest-open demonic roar.
pub const r: Clip = .{ .hit = 0, .blend_in = 0.03, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.07, .e = .out, .p = .{ .hip = .{ -0.04, -0.22, 0 }, .spine = .{ -0.22, 0, 0 }, .chest = .{ -0.20, 0, 0 }, .head = .{ 0.26, 0, 0 }, .hand_r = .{ 0.26, -0.18, 0.12 }, .weapon = .{ 1.55, 0.20, -0.20 }, .hand_l = .{ 0.26, -0.18, -0.12 } } },
    .{ .t = 0.18, .e = .snap, .p = .{ .hip = .{ -0.02, 0.06, 0 }, .spine = .{ 0.28, 0, 0 }, .chest = .{ 0.34, 0, 0 }, .head = .{ -0.42, 0, 0 }, .hand_r = .{ -0.14, 0.16, 0.46 }, .weapon = .{ 0.65, -0.25, -0.45 }, .hand_l = .{ -0.12, 0.14, -0.46 }, .fx = .{ 2.2, 0, 0 } } },
    .{ .t = 0.34, .e = .io, .p = .{ .hip = .{ -0.01, 0.04, 0 }, .spine = .{ 0.24, 0, 0 }, .chest = .{ 0.30, 0, 0 }, .head = .{ -0.36, 0, 0 }, .hand_r = .{ -0.12, 0.14, 0.44 }, .weapon = .{ 0.85, -0.20, -0.40 }, .hand_l = .{ -0.10, 0.12, -0.44 }, .fx = .{ 1.8, 0, 0 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{
    .hip = .{ 0.12, -0.18, 0 },
    .spine = .{ -0.36, 0, 0 },
    .chest = .{ -0.30, 0, -0.10 },
    .head = .{ 0.50, 0, 0.10 },
    .hand_r = .{ -0.08, -0.30, 0.30 },
    .weapon = .{ 1.95, 0.22, -0.22 },
    .hand_l = .{ 0.36, -0.22, -0.20 },
    .foot_r = .{ -0.34, 0.22, 0.12 },
    .foot_l = .{ 0.24, 0.16, -0.12 },
};

/// Fidget: hefts greatsword onto right shoulder, menacing tilt & ember breath, lowers back.
pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.65, .e = .io, .p = .{ .hip = .{ 0.02, -0.07, 0 }, .spine = .{ 0.08, 0, -0.16 }, .chest = .{ 0.10, 0, -0.24 }, .head = .{ 0.02, 0, 0.40 }, .hand_r = .{ 0.18, 0.05, 0.26 }, .weapon = .{ 1.25, 0.28, -0.10 }, .hand_l = .{ 0.24, -0.28, -0.18 }, .fx = .{ 0.8, 0, 0 } } },
    .{ .t = 1.45, .e = .io, .p = .{ .hip = .{ 0.01, -0.06, 0 }, .spine = .{ 0.06, 0, 0.10 }, .chest = .{ 0.08, 0, 0.14 }, .head = .{ 0.04, 0, -0.32 }, .hand_r = .{ 0.18, 0.02, 0.26 }, .weapon = .{ 1.32, 0.26, -0.12 }, .hand_l = .{ 0.22, -0.30, -0.16 }, .fx = .{ 0.5, 0, 0 } } },
    .{ .t = 2.40, .e = .io, .p = stance },
} };

/// Looping recall: greatsword planted straight down in front, head bowed over pommel, slow flame breath.
const recall_base: rig.Pose = .{
    .hip = .{ 0, -0.10, 0 },
    .spine = .{ -0.06, 0, 0 },
    .chest = .{ -0.08, 0, 0 },
    .head = .{ 0.22, 0, 0 },
    .hand_r = .{ 0.32, -0.24, 0.04 },
    .weapon = .{ 3.12, 0, 0 },
    .hand_l = .{ 0.30, -0.26, -0.04 },
    .fx = .{ 0.4, 0.2, 0 },
};
pub const recall: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.25, .keys = &.{
    .{ .t = 0, .p = recall_base },
    .{ .t = 1.2, .e = .io, .p = .{ .hip = .{ 0, -0.08, 0 }, .spine = .{ 0.02, 0, 0 }, .chest = .{ 0.04, 0, 0 }, .head = .{ 0.08, 0, 0 }, .hand_r = .{ 0.32, -0.22, 0.04 }, .weapon = .{ 3.12, 0, 0 }, .hand_l = .{ 0.30, -0.24, -0.04 }, .fx = .{ 1.3, 0.6, 0 } } },
    .{ .t = 2.4, .e = .io, .p = recall_base },
} };

/// Knees buckle onto planted greatsword and collapse forward.
pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .hip = .{ -0.06, -0.08, 0 }, .spine = .{ 0.26, 0, -0.14 }, .chest = .{ 0.26, 0, -0.14 }, .head = .{ -0.40, 0, 0.2 }, .hand_r = .{ 0.14, -0.22, 0.30 }, .weapon = .{ 1.4, 0.4, 0 }, .hand_l = .{ 0.10, -0.24, -0.30 } } },
    .{ .t = 0.55, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.34, -0.46, 0.12 }, .weapon = .{ -1.9, 0.2, 0 }, .hand_l = .{ 0.30, -0.48, -0.12 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.62, 0, 0 }, .chest = .{ -0.52, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.34, -0.48, 0.12 }, .weapon = .{ -1.9, 0.2, 0 }, .hand_l = .{ 0.30, -0.50, -0.12 } } },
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
    .lean = 0.16,
    .weapon_tip = .{ 0, 1.26, 0 },
    .gait = .{ .stride_k = 1.16, .stance = 0.56, .width = 1.15, .lift = 0.9, .drop = 1.1, .sway = 1.5, .bounce = 0.02, .torso_pitch = 0.03, .hand_r = .{ 0.12, -0.36, 0.24 }, .hand_l = .{ 0.18, -0.34, -0.18 }, .weapon = .{ 2.05, 0.22, -0.22 } },
};

comptime {
    const def = data.hero(.aatrox);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
