//! 磐 key poses. Timing and intent: docs/heroes.md. Seconds; `hit` must equal the ability's windup (checked below).
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Key = rig.Key;
const Clip = rig.Clip;
const pi = 3.14159;

const stance: rig.Pose = .{};

/// Forehand: drag the mill back, then haul it across at hip height.
pub const attack_a: Clip = .{ .hit = 0.30, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.22, .e = .io, .p = .{ .hip = .{ -0.06, -0.07, 0.03 }, .hip_r = .{ 0, 0, -0.35 }, .spine = .{ 0.04, 0, -0.35 }, .chest = .{ 0.05, 0, -0.45 }, .head = .{ 0.02, 0, 0.7 }, .hand_r = .{ -0.24, -0.19, 0.31 }, .weapon = .{ 1.15, 0.45, 0 }, .hand_l = .{ 0.44, -0.16, 0.02 } } },
    .{ .t = 0.30, .e = .in, .p = .{ .hip = .{ 0.08, -0.10, -0.02 }, .hip_r = .{ -0.05, 0, 0.30 }, .spine = .{ -0.16, 0, 0.30 }, .chest = .{ -0.14, 0, 0.40 }, .head = .{ 0.16, 0, -0.45 }, .hand_r = .{ 0.44, -0.23, -0.06 }, .weapon = .{ -1.50, 0.25, 0.35 }, .hand_l = .{ 0.22, -0.30, -0.20 }, .foot_r = .{ -0.17, 0.10, 0.19 }, .foot_l = .{ 0.22, 0.10, -0.19 }, .toe = .{ -0.25, 0, 0 } } },
    .{ .t = 0.40, .e = .out, .p = .{ .hip = .{ 0.08, -0.11, -0.03 }, .hip_r = .{ -0.06, 0, 0.35 }, .spine = .{ -0.16, 0, 0.26 }, .chest = .{ -0.12, 0, 0.32 }, .head = .{ 0.14, 0, -0.6 }, .hand_r = .{ 0.33, -0.30, -0.29 }, .weapon = .{ -1.85, 0.2, 1.15 }, .hand_l = .{ 0.10, -0.34, -0.24 }, .foot_r = .{ -0.17, 0.10, 0.19 }, .foot_l = .{ 0.22, 0.10, -0.19 }, .toe = .{ -0.3, 0, 0 } } },
    .{ .t = 0.75, .e = .io, .p = stance },
} };
/// Backhand overhead: second beat of the chain.
pub const attack_b: Clip = .{ .hit = 0.30, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.22, .e = .io, .p = .{ .hip = .{ -0.05, -0.02, 0.00 }, .spine = .{ 0.14, 0, 0.10 }, .chest = .{ 0.18, 0, 0.10 }, .head = .{ -0.2, 0, -0.15 }, .hand_r = .{ 0.06, 0.32, 0.05 }, .weapon = .{ 0.85, -0.15, 0 }, .hand_l = .{ 0.42, -0.10, -0.02 } } },
    .{ .t = 0.30, .e = .in, .p = .{ .hip = .{ 0.10, -0.14, 0.00 }, .spine = .{ -0.28, 0, 0 }, .chest = .{ -0.26, 0, 0 }, .head = .{ 0.35, 0, 0 }, .hand_r = .{ 0.46, -0.26, -0.06 }, .weapon = .{ -1.75, 0, 0.05 }, .hand_l = .{ 0.10, -0.32, -0.22 }, .foot_l = .{ 0.23, 0.10, -0.18 }, .foot_r = .{ -0.19, 0.10, 0.19 }, .toe = .{ -0.3, 0, 0 } } },
    .{ .t = 0.42, .e = .out, .p = .{ .hip = .{ 0.10, -0.16, 0.00 }, .spine = .{ -0.30, 0, 0 }, .chest = .{ -0.28, 0, 0 }, .head = .{ 0.36, 0, 0 }, .hand_r = .{ 0.42, -0.33, -0.06 }, .weapon = .{ -2.0, 0, 0.05 }, .hand_l = .{ 0.08, -0.32, -0.22 }, .foot_l = .{ 0.23, 0.10, -0.18 }, .foot_r = .{ -0.19, 0.10, 0.19 }, .toe = .{ -0.3, 0, 0 } } },
    .{ .t = 0.80, .e = .io, .p = stance },
} };

/// Q 裂岳: wind the torso around, heave the warhammer from far right to far left along the ground.
pub const q: Clip = .{ .hit = 0.34, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.20, .e = .out, .p = .{ .hip = .{ -0.08, -0.13, 0.06 }, .hip_r = .{ 0, 0, -0.45 }, .spine = .{ -0.08, 0, -0.32 }, .chest = .{ -0.04, 0.10, -0.42 }, .head = .{ 0.06, 0, 0.9 }, .hand_r = .{ -0.28, -0.30, 0.35 }, .weapon = .{ 1.75, 0.35, 0 }, .hand_l = .{ 0.46, -0.10, 0.14 }, .foot_l = .{ 0.22, 0.10, -0.21 }, .foot_r = .{ -0.19, 0.10, 0.22 }, .fx = .{ 0.5, 0, 0 } } },
    .{ .t = 0.27, .e = .io, .p = .{ .hip = .{ -0.10, -0.14, 0.07 }, .hip_r = .{ 0, 0, -0.50 }, .spine = .{ -0.08, 0, -0.36 }, .chest = .{ -0.04, 0.12, -0.46 }, .head = .{ 0.06, 0, 1.0 }, .hand_r = .{ -0.29, -0.30, 0.37 }, .weapon = .{ 1.80, 0.40, 0 }, .hand_l = .{ 0.46, -0.10, 0.14 }, .foot_l = .{ 0.22, 0.10, -0.21 }, .foot_r = .{ -0.19, 0.10, 0.22 }, .fx = .{ 0.9, 0, 0 } } },
    .{ .t = 0.34, .e = .in, .p = .{ .hip = .{ 0.11, -0.19, 0.00 }, .hip_r = .{ -0.10, 0, 0.25 }, .spine = .{ -0.26, 0, 0.30 }, .chest = .{ -0.20, 0, 0.35 }, .head = .{ 0.30, 0, -0.5 }, .hand_r = .{ 0.46, -0.26, -0.02 }, .weapon = .{ -1.95, 0.35, 0.20 }, .hand_l = .{ 0.14, -0.30, -0.26 }, .foot_l = .{ 0.29, 0.10, -0.22 }, .foot_r = .{ -0.22, 0.12, 0.21 }, .toe = .{ -0.4, 0, 0 }, .fx = .{ 1.4, 0, 0 } } },
    .{ .t = 0.44, .e = .out, .p = .{ .hip = .{ 0.13, -0.20, -0.03 }, .hip_r = .{ -0.10, 0, 0.45 }, .spine = .{ -0.24, 0, 0.34 }, .chest = .{ -0.16, 0, 0.40 }, .head = .{ 0.28, 0, -0.6 }, .hand_r = .{ 0.28, -0.32, -0.39 }, .weapon = .{ -1.90, 0.2, 1.7 }, .hand_l = .{ -0.02, -0.34, -0.30 }, .foot_l = .{ 0.29, 0.10, -0.22 }, .foot_r = .{ -0.22, 0.12, 0.21 }, .toe = .{ -0.45, 0, 0 }, .fx = .{ 0.7, 0, 0 } } },
    .{ .t = 0.62, .e = .io, .p = .{ .hip = .{ 0.06, -0.12, -0.02 }, .hip_r = .{ -0.04, 0, 0.40 }, .spine = .{ -0.14, 0, 0.25 }, .chest = .{ -0.10, 0, 0.30 }, .head = .{ 0.16, 0, -0.4 }, .hand_r = .{ 0.31, -0.35, -0.11 }, .weapon = .{ -2.5, 0.1, 0.8 } } },
    .{ .t = 0.92, .e = .io, .p = stance },
} };

/// W 磐壁: plant the warhammer, draw the diamond shields inward over the heart, then lock the bastion guard.
pub const w: Clip = .{ .hit = 0.24, .blend_out = 0.28, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ -0.03, -0.16, 0.00 }, .spine = .{ -0.24, 0, 0 }, .chest = .{ -0.26, 0, 0.10 }, .head = .{ -0.22, 0, 0 }, .hand_r = .{ 0.28, -0.37, -0.02 }, .weapon = .{ 3.14, 0, 0 }, .hand_l = .{ 0.44, -0.10, 0.28 }, .fx = .{ 0.3, 0.2, 0 } } },
    .{ .t = 0.24, .e = .io, .p = .{ .hip = .{ -0.03, -0.17, 0.00 }, .spine = .{ -0.26, 0, 0 }, .chest = .{ -0.28, 0, 0.10 }, .head = .{ -0.24, 0, 0 }, .hand_r = .{ 0.28, -0.39, -0.02 }, .weapon = .{ 3.14, 0, 0 }, .hand_l = .{ 0.44, -0.10, 0.30 }, .fx = .{ 0.6, 0.4, 0 } } },
    .{ .t = 0.38, .e = .over, .p = .{ .hip = .{ 0.00, 0.00, 0.00 }, .spine = .{ 0.12, 0, 0 }, .chest = .{ 0.20, 0, 0 }, .head = .{ -0.10, 0, 0 }, .hand_r = .{ 0.22, -0.35, 0.13 }, .weapon = .{ 3.10, -0.1, 0 }, .hand_l = .{ 0.38, -0.04, -0.14 }, .fx = .{ 1.4, 0.8, 0 } } },
    .{ .t = 0.80, .e = .io, .p = stance },
} };

/// E 破关: rock back on the heel, brace the left pauldron, then surge forward behind the shield and slam down.
pub const e: Clip = .{ .hit = 0.24, .blend_out = 0.25, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .hip = .{ -0.16, -0.12, 0.00 }, .hip_r = .{ 0.10, 0, 0 }, .spine = .{ 0.16, 0, 0 }, .chest = .{ 0.16, 0, 0.10 }, .head = .{ -0.2, 0, 0 }, .hand_r = .{ -0.28, -0.26, 0.22 }, .weapon = .{ 1.7, 0.2, 0 }, .hand_l = .{ 0.36, -0.14, 0.10 }, .foot_r = .{ -0.24, 0.10, 0.19 }, .foot_l = .{ 0.16, 0.14, -0.16 }, .toe = .{ 0, 0.5, 0 }, .fx = .{ 0.8, 0, 0 } } },
    .{ .t = 0.24, .e = .in, .p = .{ .hip = .{ 0.13, -0.13, 0.00 }, .hip_r = .{ -0.42, 0, 0.14 }, .spine = .{ -0.34, 0, 0.16 }, .chest = .{ -0.24, 0, 0.28 }, .head = .{ 0.7, 0, -0.3 }, .hand_r = .{ -0.28, -0.32, 0.24 }, .weapon = .{ 1.5, 0.15, 0 }, .hand_l = .{ 0.52, -0.02, 0.24 }, .shield = .{ 0.15, -0.12, 0.25 }, .foot_r = .{ -0.36, 0.22, 0.16 }, .foot_l = .{ 0.24, 0.12, -0.15 }, .toe = .{ -0.9, 0, 0 }, .fx = .{ 1.4, 0, 0 } } },
    .{ .t = 0.60, .e = .linear, .p = .{ .hip = .{ 0.16, -0.14, 0.00 }, .hip_r = .{ -0.42, 0, 0.14 }, .spine = .{ -0.36, 0, 0.16 }, .chest = .{ -0.24, 0, 0.28 }, .head = .{ 0.75, 0, -0.3 }, .hand_r = .{ -0.31, -0.30, 0.26 }, .weapon = .{ 1.4, 0.15, 0 }, .hand_l = .{ 0.52, -0.02, 0.24 }, .shield = .{ 0.15, -0.12, 0.25 }, .foot_r = .{ -0.29, 0.30, 0.16 }, .foot_l = .{ 0.26, 0.12, -0.15 }, .toe = .{ -0.9, 0, 0 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 0.90, .e = .io, .p = stance },
} };
/// Played from the landing of E.
pub const bash: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.2, .keys = &.{
    .{ .t = 0, .p = .{ .hip = .{ 0.19, -0.19, 0.00 }, .hip_r = .{ -0.36, 0, 0 }, .spine = .{ -0.30, 0, 0.3 }, .chest = .{ -0.22, 0, 0.35 }, .head = .{ 0.6, 0, -0.4 }, .hand_r = .{ -0.28, -0.26, 0.28 }, .weapon = .{ 1.5, 0.3, 0 }, .hand_l = .{ 0.52, 0.0, 0.16 }, .shield = .{ 0.12, -0.10, 0.22 }, .foot_l = .{ 0.33, 0.10, -0.18 }, .foot_r = .{ -0.29, 0.14, 0.19 }, .toe = .{ -0.6, 0, 0 }, .fx = .{ 1.6, 0, 0 } } },
    .{ .t = 0.10, .e = .snap, .p = .{ .hip = .{ 0.08, -0.17, 0.00 }, .hip_r = .{ -0.10, 0, 0.35 }, .spine = .{ -0.14, 0, 0.5 }, .chest = .{ -0.10, 0, 0.58 }, .head = .{ 0.2, 0, -0.8 }, .hand_r = .{ -0.09, -0.32, 0.28 }, .weapon = .{ 2.2, 0.3, 0 }, .hand_l = .{ 0.46, 0.12, -0.20 }, .foot_l = .{ 0.29, 0.10, -0.19 }, .foot_r = .{ -0.24, 0.10, 0.19 }, .fx = .{ 1.0, 0, 0 } } },
    .{ .t = 0.50, .e = .io, .p = stance },
} };

/// R 镇岳阵: raise the warhammer, hold, slam it down between his feet as the six diamond shields expand outward.
pub const r: Clip = .{ .hit = 0.60, .blend_out = 0.3, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ -0.02, -0.17, 0.00 }, .spine = .{ -0.2, 0, -0.2 }, .chest = .{ -0.2, 0, -0.2 }, .head = .{ -0.1, 0, 0.1 }, .hand_r = .{ 0.09, -0.40, 0.13 }, .weapon = .{ 2.8, 0.1, 0 }, .hand_l = .{ 0.30, -0.34, -0.14 }, .fx = .{ 0.4, 0, 0 } } },
    .{ .t = 0.40, .e = .out, .p = .{ .hip = .{ -0.04, 0.01, 0.00 }, .spine = .{ 0.22, 0, 0 }, .chest = .{ 0.26, 0, 0 }, .head = .{ -0.35, 0, 0 }, .hand_r = .{ 0.09, 0.42, -0.02 }, .weapon = .{ 0.55, -0.1, 0 }, .hand_l = .{ 0.12, 0.10, -0.46 }, .toe = .{ -0.25, -0.2, 0 }, .foot_r = .{ -0.09, 0.13, 0.21 }, .foot_l = .{ 0.09, 0.12, -0.21 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 0.52, .e = .io, .p = .{ .hip = .{ -0.06, 0.03, 0.00 }, .spine = .{ 0.26, 0, 0 }, .chest = .{ 0.30, 0, 0 }, .head = .{ -0.4, 0, 0 }, .hand_r = .{ 0.04, 0.46, -0.02 }, .weapon = .{ 0.80, -0.1, 0 }, .hand_l = .{ 0.10, 0.14, -0.48 }, .toe = .{ -0.3, -0.25, 0 }, .foot_r = .{ -0.09, 0.14, 0.21 }, .foot_l = .{ 0.09, 0.13, -0.21 }, .fx = .{ 2.0, 0, 0 } } },
    .{ .t = 0.60, .e = .in, .p = .{ .hip = .{ 0.03, -0.24, 0.00 }, .spine = .{ -0.40, 0, 0 }, .chest = .{ -0.36, 0, 0 }, .head = .{ 0.4, 0, 0 }, .hand_r = .{ 0.40, -0.32, -0.20 }, .weapon = .{ -2.3, 0, 0.1 }, .hand_l = .{ 0.0, -0.30, -0.40 }, .foot_r = .{ -0.13, 0.10, 0.25 }, .foot_l = .{ 0.13, 0.10, -0.25 }, .fx = .{ 2.4, 0, 0 } } },
    .{ .t = 0.80, .e = .out, .p = .{ .hip = .{ 0.02, -0.22, 0.00 }, .spine = .{ -0.30, 0, 0 }, .chest = .{ -0.26, 0, 0 }, .head = .{ 0.3, 0, 0 }, .hand_r = .{ 0.39, -0.32, -0.17 }, .weapon = .{ -2.4, 0, 0.1 }, .hand_l = .{ 0.04, -0.32, -0.36 }, .foot_r = .{ -0.13, 0.10, 0.25 }, .foot_l = .{ 0.13, 0.10, -0.25 }, .fx = .{ 1.6, 0, 0 } } },
    .{ .t = 1.15, .e = .io, .p = stance },
} };
/// The shell slams home.
pub const reform: Clip = .{ .hit = 0, .blend_in = 0.05, .blend_out = 0.25, .keys = &.{
    .{ .t = 0, .p = .{ .hip = .{ 0.00, -0.19, 0.00 }, .spine = .{ -0.2, 0, 0 }, .chest = .{ -0.24, 0, 0 }, .head = .{ 0.1, 0, 0 }, .hand_r = .{ 0.18, -0.35, -0.09 }, .hand_l = .{ 0.36, -0.30, 0.20 }, .fx = .{ 2.0, 0, 0 } } },
    .{ .t = 0.16, .e = .over, .p = .{ .hip = .{ 0.00, 0.03, 0.00 }, .spine = .{ 0.18, 0, 0 }, .chest = .{ 0.24, 0, 0 }, .head = .{ -0.25, 0, 0 }, .hand_r = .{ 0.06, -0.26, 0.31 }, .weapon = .{ 2.6, 0.3, 0 }, .hand_l = .{ 0.10, -0.24, -0.36 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 0.60, .e = .io, .p = stance },
} };

/// A mill-heft weight check, shrug of the shoulders and a look around; plays when he has stood still a while.
pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.4, .blend_out = 0.6, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.75, .e = .io, .p = .{ .chest = .{ 0.04, 0, 0.28 }, .head = .{ 0.02, 0, 0.52 }, .hand_r = .{ 0.30, -0.20, 0.14 }, .weapon = .{ 2.85, 0.08, 0 }, .hand_l = .{ 0.30, -0.34, -0.10 } } },
    .{ .t = 1.60, .e = .io, .p = .{ .hip = .{ 0.00, -0.04, 0.04 }, .chest = .{ -0.02, 0.05, -0.22 }, .head = .{ -0.15, 0.08, -0.5 }, .hand_r = .{ 0.32, -0.26, 0.12 }, .weapon = .{ 3.04, 0.04, 0 }, .fx = .{ 0.5, 0, 0 } } },
    .{ .t = 2.40, .e = .io, .p = .{ .hip = .{ 0.00, -0.01, 0.00 }, .spine = .{ 0.06, 0, 0 }, .chest = .{ 0.10, 0, 0 }, .head = .{ -0.2, 0, 0 }, .fx = .{ 0.9, 0, 0 } } },
    .{ .t = 3.20, .e = .io, .p = stance },
} };
/// Looping recall meditation: mill planted straight down, left shield tucked over the heart, slow golden kiln breath.
const recall_base: rig.Pose = .{
    .hip = .{ 0, -0.12, 0 },
    .spine = .{ -0.04, 0, 0 },
    .chest = .{ -0.04, 0, 0 },
    .head = .{ 0.10, 0, 0 },
    .hand_r = .{ 0.30, -0.36, 0.04 },
    .weapon = .{ 3.14, 0, 0 },
    .hand_l = .{ 0.36, -0.14, 0.20 },
    .fx = .{ 0.3, 0.2, 0 },
};
pub const recall: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.25, .keys = &.{
    .{ .t = 0, .p = recall_base },
    .{ .t = 1.2, .e = .io, .p = .{ .hip = .{ 0, -0.10, 0 }, .spine = .{ 0.06, 0, 0 }, .chest = .{ 0.10, 0, 0 }, .head = .{ -0.10, 0, 0 }, .hand_r = .{ 0.30, -0.36, 0.04 }, .weapon = .{ 3.14, 0, 0 }, .hand_l = .{ 0.38, -0.10, 0.24 }, .fx = .{ 1.1, 0.5, 0 } } },
    .{ .t = 2.4, .e = .io, .p = recall_base },
} };
/// Slump of the empty vessel.
pub const death: Clip = .{ .hit = 0, .blend_in = 0.05, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .hip = .{ -0.08, 0.01, 0.00 }, .spine = .{ 0.3, 0, 0.2 }, .chest = .{ 0.3, 0, 0.2 }, .head = .{ -0.5, 0, 0 }, .hand_r = .{ -0.09, -0.09, 0.37 }, .hand_l = .{ 0, -0.1, -0.4 }, .weapon = .{ 1.6, 0.6, 0 } } },
    .{ .t = 0.55, .e = .in, .p = .{ .hip = .{ 0.00, -0.37, 0.00 }, .hip_r = .{ -0.1, 0, 0 }, .spine = .{ -0.5, 0, 0 }, .chest = .{ -0.5, 0.1, 0 }, .head = .{ 0.5, 0.2, 0 }, .hand_r = .{ 0.28, -0.44, 0.09 }, .weapon = .{ -1.8, 0.3, 0 }, .hand_l = .{ 0.26, -0.50, -0.06 }, .foot_r = .{ -0.29, 0.10, 0.18 }, .foot_l = .{ 0.16, 0.10, -0.19 }, .toe = .{ -0.9, 0, 0 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.00, -0.39, 0.00 }, .hip_r = .{ -0.1, 0, 0 }, .spine = .{ -0.55, 0, 0 }, .chest = .{ -0.55, 0.1, 0 }, .head = .{ 0.5, 0.25, 0 }, .hand_r = .{ 0.28, -0.46, 0.09 }, .weapon = .{ -1.8, 0.3, 0 }, .hand_l = .{ 0.26, -0.52, -0.06 }, .foot_r = .{ -0.29, 0.10, 0.18 }, .foot_l = .{ 0.16, 0.10, -0.19 }, .toe = .{ -0.9, 0, 0 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{
    .attack_a = &attack_a,
    .attack_b = &attack_b,
    .casts = casts,
    .fidget = &fidget,
    .death = &death,
    .dash = e.sample(e.hit + 0.02),
    .burst = &r,
    .recall = &recall,
    .weapon_tip = .{ 0, 0.76, 0 },
    .gait = .{ .asym = 0.08, .stride_k = 1.15, .stance = 0.60, .width = 1.25, .lift = 0.8, .drop = 2.2, .sway = 1.2, .hand_r = .{ 0.10, -0.34, 0.20 }, .weapon = .{ 2.00, 0.25, -0.10 } },
};

comptime {
    const def = data.hero(.warden);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
