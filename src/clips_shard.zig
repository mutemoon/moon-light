//! 缺 key poses: 折断悬浮符文阔剑，敏捷斜斩与旋身连斩。
//! Weapon space: rz=0 up, rz=-pi/2 forward, rz=+pi/2 back, rz=pi down. Stance & gait.weapon kept positive to avoid slerp flips.
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0.01, -0.06, 0 },
    .spine = .{ -0.04, 0, -0.05 },
    .chest = .{ -0.03, 0, -0.08 },
    .head = .{ 0.06, 0.04, 0.08 },
    .hand_r = .{ 0.24, -0.34, 0.18 },
    .weapon = .{ 1.85, 0.16, -0.18 },
    .hand_l = .{ 0.12, -0.40, -0.18 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ -0.03, -0.10, 0.03 }, .spine = .{ -0.06, 0, -0.34 }, .chest = .{ -0.06, 0, -0.44 }, .head = .{ 0.08, 0, 0.45 }, .hand_r = .{ -0.10, -0.28, 0.34 }, .weapon = .{ 1.55, 0.30, -0.58 }, .hand_l = .{ 0.28, -0.24, 0.05 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.03, -0.11, 0.03 }, .spine = .{ -0.06, 0, -0.36 }, .chest = .{ -0.06, 0, -0.46 }, .head = .{ 0.08, 0, 0.48 }, .hand_r = .{ -0.12, -0.28, 0.36 }, .weapon = .{ 1.58, 0.30, -0.62 }, .hand_l = .{ 0.28, -0.24, 0.05 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.06, -0.02 }, .spine = .{ -0.02, 0, 0.36 }, .chest = .{ 0.04, 0, 0.48 }, .head = .{ 0.04, 0, -0.46 }, .hand_r = .{ 0.44, -0.10, -0.22 }, .weapon = .{ -1.52, 0.15, 0.95 }, .hand_l = .{ 0.02, -0.34, -0.22 }, .foot_l = .{ 0.28, 0.10, -0.18 }, .foot_r = .{ -0.18, 0.10, 0.18 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.07, -0.05, -0.03 }, .chest = .{ 0.06, 0, 0.52 }, .hand_r = .{ 0.26, -0.08, -0.36 }, .weapon = .{ -1.45, 0.15, 1.45 }, .hand_l = .{ -0.04, -0.34, -0.22 }, .foot_l = .{ 0.28, 0.10, -0.18 }, .foot_r = .{ -0.18, 0.10, 0.18 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ -0.02, -0.08, -0.02 }, .chest = .{ 0.02, 0, 0.42 }, .head = .{ 0.08, 0, -0.38 }, .hand_r = .{ 0.12, -0.08, -0.28 }, .weapon = .{ -1.32, 0.18, 1.25 }, .hand_l = .{ 0.26, -0.30, -0.10 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.02, -0.09, -0.02 }, .chest = .{ 0.02, 0, 0.44 }, .head = .{ 0.08, 0, -0.40 }, .hand_r = .{ 0.10, -0.08, -0.30 }, .weapon = .{ -1.35, 0.18, 1.30 }, .hand_l = .{ 0.26, -0.30, -0.10 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.09, -0.12, 0.02 }, .spine = .{ -0.14, 0, -0.32 }, .chest = .{ -0.10, 0, -0.44 }, .head = .{ 0.16, 0, 0.44 }, .hand_r = .{ 0.38, -0.22, 0.34 }, .weapon = .{ -1.55, 0.10, -1.00 }, .hand_l = .{ 0.08, -0.40, -0.24 }, .foot_r = .{ -0.20, 0.10, 0.18 }, .foot_l = .{ 0.24, 0.10, -0.16 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.08, -0.10, 0.03 }, .chest = .{ -0.10, 0, -0.48 }, .hand_r = .{ 0.20, -0.24, 0.40 }, .weapon = .{ -1.75, 0.10, -1.40 }, .foot_r = .{ -0.20, 0.10, 0.18 } } },
    .{ .t = 0.64, .e = .io, .p = stance },
} };

/// Q1 折舞一段 (hit 0.18): swift dashing right-to-left horizontal slash.
pub const q: Clip = .{ .hit = 0.18, .blend_in = 0.04, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .out, .p = .{ .hip = .{ -0.03, -0.14, 0.03 }, .spine = .{ -0.14, 0, -0.38 }, .chest = .{ -0.14, 0, -0.50 }, .hand_r = .{ -0.10, -0.22, 0.36 }, .weapon = .{ 1.55, 0.28, -0.70 }, .hand_l = .{ 0.30, -0.22, 0.04 } } },
    .{ .t = 0.13, .e = .io, .p = .{ .hip = .{ -0.04, -0.15, 0.03 }, .spine = .{ -0.14, 0, -0.40 }, .chest = .{ -0.14, 0, -0.52 }, .hand_r = .{ -0.12, -0.22, 0.38 }, .weapon = .{ 1.58, 0.28, -0.74 }, .hand_l = .{ 0.30, -0.22, 0.04 } } },
    .{ .t = 0.18, .e = .in, .p = .{ .hip = .{ 0.10, -0.10, -0.02 }, .spine = .{ -0.08, 0, 0.42 }, .chest = .{ -0.06, 0, 0.56 }, .hand_r = .{ 0.46, -0.10, -0.28 }, .weapon = .{ -1.52, 0.12, 1.15 }, .hand_l = .{ -0.06, -0.34, -0.26 }, .foot_l = .{ 0.28, 0.10, -0.18 } } },
    .{ .t = 0.30, .e = .out, .p = .{ .hip = .{ 0.08, -0.09, -0.03 }, .chest = .{ -0.04, 0, 0.58 }, .hand_r = .{ 0.26, -0.10, -0.38 }, .weapon = .{ -1.48, 0.12, 1.55 } } },
    .{ .t = 0.52, .e = .io, .p = stance },
} };

/// Q2 折舞二段 (hit 0.18): whirling reverse horizontal back-cut left-to-right.
pub const q2: Clip = .{ .hit = 0.18, .blend_in = 0.04, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .out, .p = .{ .hip = .{ -0.03, -0.12, -0.03 }, .spine = .{ -0.12, 0, 0.38 }, .chest = .{ -0.10, 0, 0.50 }, .head = .{ 0.08, 0, -0.45 }, .hand_r = .{ 0.10, -0.10, -0.32 }, .weapon = .{ -1.35, 0.15, 1.35 }, .hand_l = .{ 0.24, -0.28, -0.10 } } },
    .{ .t = 0.13, .e = .io, .p = .{ .hip = .{ -0.03, -0.13, -0.03 }, .spine = .{ -0.12, 0, 0.40 }, .chest = .{ -0.10, 0, 0.52 }, .head = .{ 0.08, 0, -0.48 }, .hand_r = .{ 0.08, -0.10, -0.34 }, .weapon = .{ -1.38, 0.15, 1.40 }, .hand_l = .{ 0.24, -0.28, -0.10 } } },
    .{ .t = 0.18, .e = .in, .p = .{ .hip = .{ 0.10, -0.12, 0.02 }, .spine = .{ -0.12, 0, -0.42 }, .chest = .{ -0.06, 0, -0.56 }, .head = .{ 0.14, 0, 0.50 }, .hand_r = .{ 0.44, -0.18, 0.34 }, .weapon = .{ -1.55, 0.10, -1.25 }, .hand_l = .{ 0.06, -0.38, -0.24 }, .foot_r = .{ -0.22, 0.10, 0.18 } } },
    .{ .t = 0.30, .e = .out, .p = .{ .hip = .{ 0.08, -0.10, 0.03 }, .chest = .{ -0.06, 0, -0.58 }, .hand_r = .{ 0.22, -0.22, 0.40 }, .weapon = .{ -1.72, 0.10, -1.60 } } },
    .{ .t = 0.52, .e = .io, .p = stance },
} };

/// Q3 折舞三段 (hit 0.18): leaping somersault crescent slam over thin walls.
pub const q3: Clip = .{ .hit = 0.18, .blend_in = 0.03, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.11, .e = .out, .p = .{ .hip = .{ 0.04, 0.36, 0 }, .spine = .{ 0.26, 0, -0.10 }, .chest = .{ 0.30, 0, -0.14 }, .head = .{ -0.28, 0, 0.10 }, .hand_r = .{ 0.08, 0.48, 0.12 }, .weapon = .{ 0.90, -0.10, 0 }, .hand_l = .{ 0.12, 0.42, -0.08 }, .foot_r = .{ -0.22, 0.44, 0.16 }, .foot_l = .{ 0.16, 0.42, -0.16 }, .toe = .{ -0.45, -0.45, 0 } } },
    .{ .t = 0.18, .e = .in, .p = .{ .hip = .{ 0.14, -0.24, 0 }, .spine = .{ -0.36, 0, 0.12 }, .chest = .{ -0.34, 0, 0.18 }, .head = .{ 0.34, 0, -0.14 }, .hand_r = .{ 0.48, -0.36, 0.02 }, .weapon = .{ -2.15, 0, 0.08 }, .hand_l = .{ 0.40, -0.36, -0.06 }, .foot_r = .{ -0.24, 0.10, 0.20 }, .foot_l = .{ 0.30, 0.10, -0.20 }, .fx = .{ 1.5, 0, 0 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.12, -0.20, 0 }, .spine = .{ -0.28, 0, 0.10 }, .chest = .{ -0.26, 0, 0.14 }, .hand_r = .{ 0.42, -0.36, 0.04 }, .weapon = .{ -2.25, 0, 0.08 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

/// W 震鸣 (hit 0, cast lock 0.25s): instant shockwave plunge into the stone, then 0.25s cast-lock hold and recovery.
pub const w: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = .{ .hip = .{ 0.04, -0.14, 0 }, .spine = .{ -0.18, 0, 0 }, .chest = .{ -0.16, 0, 0 }, .head = .{ 0.18, 0, 0 }, .hand_r = .{ 0.34, -0.22, 0.08 }, .weapon = .{ 2.55, 0, 0 }, .hand_l = .{ 0.30, -0.20, -0.08 }, .fx = .{ 1.4, 0, 0 } } },
    .{ .t = 0.06, .e = .out, .p = .{ .hip = .{ 0.06, -0.22, 0 }, .spine = .{ -0.28, 0, 0 }, .chest = .{ -0.26, 0, 0 }, .head = .{ 0.26, 0, 0 }, .hand_r = .{ 0.38, -0.44, 0.06 }, .weapon = .{ 3.05, 0, 0 }, .hand_l = .{ 0.34, -0.42, -0.06 }, .foot_r = .{ -0.22, 0.10, 0.22 }, .foot_l = .{ 0.26, 0.10, -0.22 }, .fx = .{ 1.5, 0, 0 } } },
    .{ .t = 0.25, .e = .io, .p = .{ .hip = .{ 0.05, -0.18, 0 }, .spine = .{ -0.22, 0, 0 }, .chest = .{ -0.20, 0, 0 }, .head = .{ 0.20, 0, 0 }, .hand_r = .{ 0.34, -0.38, 0.06 }, .weapon = .{ 2.95, 0, 0 }, .hand_l = .{ 0.30, -0.36, -0.06 } } },
    .{ .t = 0.48, .e = .io, .p = stance },
} };

/// E 釉步 (hit 0): instant shielded step dash with trailing blade.
pub const e: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.15, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.11, .e = .out, .p = .{ .hip = .{ 0.10, -0.16, 0 }, .spine = .{ -0.26, 0, 0 }, .chest = .{ -0.22, 0, -0.16 }, .head = .{ 0.30, 0, 0.14 }, .hand_r = .{ -0.06, -0.34, 0.30 }, .weapon = .{ 1.95, 0.20, -0.18 }, .hand_l = .{ 0.44, -0.06, -0.10 } } },
    .{ .t = 0.36, .e = .io, .p = stance },
} };

/// R1 续刃 (hit 0.25): blade raised skyward as jade spirit reforges its missing half.
pub const r: Clip = .{ .hit = 0.25, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ -0.02, -0.06, 0 }, .spine = .{ 0.12, 0, -0.12 }, .chest = .{ 0.16, 0, -0.18 }, .head = .{ -0.14, 0, 0.12 }, .hand_r = .{ 0.22, 0.44, 0.14 }, .weapon = .{ 0.05, 0, 0 }, .hand_l = .{ 0.32, 0.02, -0.12 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 0.20, .e = .io, .p = .{ .hip = .{ -0.02, -0.05, 0 }, .spine = .{ 0.14, 0, -0.14 }, .chest = .{ 0.18, 0, -0.20 }, .head = .{ -0.16, 0, 0.14 }, .hand_r = .{ 0.22, 0.46, 0.14 }, .weapon = .{ 0.05, 0, 0 }, .hand_l = .{ 0.34, 0.04, -0.12 }, .fx = .{ 1.4, 0, 0 } } },
    .{ .t = 0.25, .e = .in, .p = .{ .hip = .{ 0.06, -0.10, 0 }, .spine = .{ -0.12, 0, 0.22 }, .chest = .{ -0.08, 0, 0.30 }, .hand_r = .{ 0.48, -0.10, -0.14 }, .weapon = .{ -1.25, 0.1, -0.35 }, .hand_l = .{ -0.06, -0.32, -0.26 }, .fx = .{ 1.4, 0, 0 } } },
    .{ .t = 0.66, .e = .io, .p = stance },
} };

/// R2 斩月 (hit 0.25): deep two-handed right coil then massive horizontal Wind Slash sweep.
pub const r2: Clip = .{ .hit = 0.25, .blend_in = 0.04, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ -0.04, -0.12, 0.04 }, .spine = .{ -0.10, 0, -0.44 }, .chest = .{ -0.08, 0, -0.56 }, .head = .{ 0.08, 0, 0.56 }, .hand_r = .{ -0.14, -0.20, 0.38 }, .weapon = .{ 1.55, 0.25, -0.80 }, .hand_l = .{ 0.18, -0.20, 0.16 } } },
    .{ .t = 0.18, .e = .io, .p = .{ .hip = .{ -0.05, -0.13, 0.04 }, .spine = .{ -0.10, 0, -0.46 }, .chest = .{ -0.08, 0, -0.58 }, .head = .{ 0.08, 0, 0.58 }, .hand_r = .{ -0.16, -0.20, 0.40 }, .weapon = .{ 1.58, 0.25, -0.84 }, .hand_l = .{ 0.18, -0.20, 0.16 }, .fx = .{ 1.4, 0, 0 } } },
    .{ .t = 0.25, .e = .in, .p = .{ .hip = .{ 0.12, -0.14, 0 }, .spine = .{ -0.12, 0, 0.44 }, .chest = .{ -0.10, 0, 0.62 }, .head = .{ 0.12, 0, -0.56 }, .hand_r = .{ 0.46, -0.12, -0.24 }, .weapon = .{ -1.55, 0.10, 1.35 }, .hand_l = .{ 0.28, -0.16, -0.24 }, .foot_l = .{ 0.30, 0.10, -0.18 }, .foot_r = .{ -0.22, 0.10, 0.18 }, .fx = .{ 2.0, 0, 0 } } },
    .{ .t = 0.40, .e = .out, .p = .{ .hip = .{ 0.10, -0.12, 0 }, .chest = .{ -0.08, 0, 0.64 }, .hand_r = .{ 0.24, -0.10, -0.40 }, .weapon = .{ -1.60, 0.10, 1.70 } } },
    .{ .t = 0.70, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.10, -0.16, 0 }, .spine = .{ -0.34, 0, 0 }, .chest = .{ -0.28, 0, -0.12 }, .head = .{ 0.45, 0, 0.12 }, .hand_r = .{ -0.18, -0.32, 0.30 }, .weapon = .{ 1.95, 0.20, -0.18 }, .hand_l = .{ 0.36, -0.18, -0.18 }, .foot_r = .{ -0.32, 0.22, 0.12 }, .foot_l = .{ 0.22, 0.16, -0.12 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.65, .e = .io, .p = .{ .hip = .{ 0.01, -0.06, 0 }, .chest = .{ 0.02, 0, -0.24 }, .head = .{ 0.04, 0, 0.28 }, .hand_r = .{ 0.34, -0.12, 0.10 }, .weapon = .{ 0.40, 0.15, -0.15 }, .hand_l = .{ 0.28, -0.18, -0.08 }, .fx = .{ 0.6, 0, 0 } } },
    .{ .t = 1.35, .e = .io, .p = .{ .hip = .{ 0.01, -0.06, 0 }, .chest = .{ 0.00, 0, 0.14 }, .head = .{ 0.04, 0, -0.20 }, .hand_r = .{ 0.30, -0.26, 0.16 }, .weapon = .{ 1.50, 0.16, -0.18 }, .hand_l = .{ 0.20, -0.32, -0.14 } } },
    .{ .t = 2.00, .e = .io, .p = stance },
} };

/// Looping recall: rune blade planted straight down before folded hands, slow jade aura breath.
const recall_base: rig.Pose = .{
    .hip = .{ 0, -0.10, 0 },
    .spine = .{ -0.04, 0, 0 },
    .chest = .{ -0.04, 0, 0 },
    .head = .{ 0.14, 0, 0 },
    .hand_r = .{ 0.30, -0.24, 0.04 },
    .weapon = .{ 3.12, 0, 0 },
    .hand_l = .{ 0.28, -0.26, -0.04 },
    .fx = .{ 0.4, 0, 0 },
};
pub const recall: Clip = .{ .hit = 0, .blend_in = 0.22, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = recall_base },
    .{ .t = 1.1, .e = .io, .p = .{ .hip = .{ 0, -0.08, 0 }, .spine = .{ 0.04, 0, 0 }, .chest = .{ 0.06, 0, 0 }, .head = .{ -0.06, 0, 0 }, .hand_r = .{ 0.30, -0.22, 0.04 }, .weapon = .{ 3.12, 0, 0 }, .hand_l = .{ 0.28, -0.24, -0.04 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 2.2, .e = .io, .p = recall_base },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ -0.04, -0.06, 0 }, .spine = .{ 0.24, 0, -0.12 }, .chest = .{ 0.24, 0, -0.12 }, .hand_r = .{ 0.08, -0.20, 0.34 }, .weapon = .{ 1.2, 0.4, 0 }, .hand_l = .{ 0.06, -0.22, -0.34 } } },
    .{ .t = 0.50, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .weapon = .{ -1.6, 0.2, 0 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .weapon = .{ -1.6, 0.2, 0 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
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
    .lean = 0.14,
    .weapon_tip = .{ 0, 1.18, 0 },
    .gait = .{ .stride_k = 0.82, .stance = 0.48, .width = 0.95, .drop = 0.8, .sway = 0.8, .bounce = 0.05, .torso_pitch = -0.14, .hand_r = .{ 0.14, -0.36, 0.20 }, .hand_l = .{ 0.16, -0.34, -0.18 }, .weapon = .{ 2.10, 0.18, -0.20 } },
};

comptime {
    const def = data.hero(.shard);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
