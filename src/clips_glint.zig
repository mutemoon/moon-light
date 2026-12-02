//! 甄 key poses: 鎏金细剑点刺决斗步法、精准招架反刺与四鉴优雅剑礼。
//! Weapon space: rz=0 up, rz=-pi/2 forward, rz=+pi/2 back, rz=pi down. Keep stance & gait.weapon negative to avoid slerp flips.
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0, -0.05, 0 },
    .hip_r = .{ 0, 0, 0.26 },
    .spine = .{ -0.04, 0, -0.14 },
    .chest = .{ -0.02, 0, -0.22 },
    .head = .{ 0.04, 0, 0.24 },
    .hand_r = .{ 0.34, -0.16, 0.04 },
    .weapon = .{ -1.55, 0, 0.12 },
    .hand_l = .{ -0.12, -0.14, -0.28 },
    .foot_r = .{ -0.16, 0.10, 0.16 },
    .foot_l = .{ 0.20, 0.10, -0.14 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ -0.04, -0.08, 0 }, .chest = .{ -0.02, 0, -0.44 }, .head = .{ 0.06, 0, 0.44 }, .hand_r = .{ 0.06, -0.14, 0.16 }, .weapon = .{ -1.58, 0, 0.25 }, .hand_l = .{ -0.18, -0.08, -0.32 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.04, -0.09, 0 }, .chest = .{ -0.02, 0, -0.46 }, .head = .{ 0.06, 0, 0.46 }, .hand_r = .{ 0.04, -0.14, 0.18 }, .weapon = .{ -1.58, 0, 0.28 }, .hand_l = .{ -0.18, -0.08, -0.32 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.12, -0.12, 0 }, .spine = .{ -0.12, 0, 0.18 }, .chest = .{ -0.08, 0, 0.30 }, .head = .{ 0.10, 0, -0.28 }, .hand_r = .{ 0.64, -0.02, -0.06 }, .weapon = .{ -1.57, 0, 0.0 }, .hand_l = .{ -0.22, -0.12, -0.36 }, .foot_l = .{ 0.32, 0.10, -0.14 }, .foot_r = .{ -0.22, 0.10, 0.16 } } },
    .{ .t = 0.30, .e = .out, .p = .{ .hip = .{ 0.10, -0.10, 0 }, .chest = .{ -0.06, 0, 0.28 }, .hand_r = .{ 0.58, -0.02, -0.04 }, .weapon = .{ -1.57, 0, 0.0 }, .foot_l = .{ 0.30, 0.10, -0.14 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ -0.02, -0.06, 0 }, .chest = .{ -0.02, 0, 0.22 }, .hand_r = .{ 0.16, -0.24, -0.18 }, .weapon = .{ -1.35, 0.18, 0.85 }, .hand_l = .{ -0.14, -0.10, -0.30 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .hip = .{ -0.02, -0.07, 0 }, .chest = .{ -0.02, 0, 0.24 }, .hand_r = .{ 0.14, -0.24, -0.20 }, .weapon = .{ -1.38, 0.18, 0.90 }, .hand_l = .{ -0.14, -0.10, -0.30 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .chest = .{ 0.04, 0, -0.36 }, .head = .{ 0.04, 0, 0.34 }, .hand_r = .{ 0.54, 0.08, 0.18 }, .weapon = .{ -1.40, 0.10, -0.65 }, .hand_l = .{ -0.20, -0.12, -0.34 }, .foot_r = .{ -0.20, 0.10, 0.16 }, .foot_l = .{ 0.26, 0.10, -0.14 } } },
    .{ .t = 0.32, .e = .out, .p = .{ .hip = .{ 0.07, -0.07, 0 }, .chest = .{ 0.04, 0, -0.38 }, .hand_r = .{ 0.44, 0.10, 0.24 }, .weapon = .{ -1.35, 0.10, -0.95 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

/// Q 点刺 (hit 0.10): explosive fencer lunge thrust.
pub const q: Clip = .{ .hit = 0.10, .blend_in = 0.03, .blend_out = 0.15, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .in, .p = .{ .hip = .{ 0.14, -0.16, 0 }, .spine = .{ -0.18, 0, 0.16 }, .chest = .{ -0.14, 0, 0.26 }, .head = .{ 0.16, 0, -0.26 }, .hand_r = .{ 0.66, -0.04, -0.04 }, .weapon = .{ -1.57, 0, 0 }, .hand_l = .{ -0.28, -0.02, -0.34 }, .foot_r = .{ -0.28, 0.10, 0.16 }, .foot_l = .{ 0.34, 0.10, -0.14 } } },
    .{ .t = 0.19, .e = .out, .p = .{ .hip = .{ 0.12, -0.14, 0 }, .spine = .{ -0.14, 0, 0.14 }, .chest = .{ -0.10, 0, 0.22 }, .hand_r = .{ 0.62, -0.04, -0.04 }, .weapon = .{ -1.57, 0, 0 }, .foot_l = .{ 0.32, 0.10, -0.14 } } },
    .{ .t = 0.44, .e = .io, .p = stance },
} };

/// W 卸势 (hit 0): crisp horizontal guard brace held across the parry window.
pub const w: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.08, .e = .out, .p = .{ .hip = .{ -0.04, -0.12, 0 }, .chest = .{ 0.04, 0, -0.12 }, .hand_r = .{ 0.36, 0.14, -0.12 }, .weapon = .{ 0.0, 0.0, 1.50 }, .hand_l = .{ 0.28, -0.06, 0.02 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.68, .e = .linear, .p = .{ .hip = .{ -0.04, -0.12, 0 }, .chest = .{ 0.04, 0, -0.12 }, .hand_r = .{ 0.36, 0.14, -0.12 }, .weapon = .{ 0.0, 0.0, 1.50 }, .hand_l = .{ 0.28, -0.06, 0.02 }, .fx = .{ 1.3, 0, 0 } } },
    .{ .t = 0.86, .e = .io, .p = stance },
} };

/// W 反刺 (parry release): explosive forward counter-lunge thrust.
pub const w_rip: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = w.sample(0.60) },
    .{ .t = 0.08, .e = .snap, .p = .{ .hip = .{ 0.14, -0.16, 0 }, .spine = .{ -0.20, 0, 0.20 }, .chest = .{ -0.16, 0, 0.32 }, .head = .{ 0.18, 0, -0.28 }, .hand_r = .{ 0.68, -0.02, -0.04 }, .weapon = .{ -1.57, 0, 0 }, .hand_l = .{ -0.30, -0.04, -0.36 }, .foot_l = .{ 0.34, 0.10, -0.14 }, .foot_r = .{ -0.26, 0.10, 0.16 }, .fx = .{ 1.5, 0, 0 } } },
    .{ .t = 0.22, .e = .out, .p = .{ .hip = .{ 0.12, -0.14, 0 }, .hand_r = .{ 0.62, -0.02, -0.04 }, .weapon = .{ -1.57, 0, 0 } } },
    .{ .t = 0.50, .e = .io, .p = stance },
} };

/// E 连刺 (hit 0): instant balanced readiness step.
pub const e: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.14, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .out, .p = .{ .hip = .{ 0.08, -0.10, 0 }, .chest = .{ -0.06, 0, -0.36 }, .hand_r = .{ 0.56, 0.02, 0.08 }, .weapon = .{ -1.57, 0, 0.1 } } },
    .{ .t = 0.34, .e = .io, .p = stance },
} };

/// R 四鉴 (hit 0.12): formal vertical rapier salute then sweeping vital flourish.
pub const r: Clip = .{ .hit = 0.12, .blend_in = 0.03, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.07, .e = .io, .p = .{ .chest = .{ 0.08, 0, 0 }, .hand_r = .{ 0.38, 0.20, 0.04 }, .weapon = .{ 0.0, 0, 0 }, .hand_l = .{ -0.16, -0.04, -0.30 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.12, .e = .in, .p = .{ .hip = .{ 0.10, -0.10, 0 }, .chest = .{ -0.06, 0, 0.42 }, .hand_r = .{ 0.54, 0.04, -0.20 }, .weapon = .{ -1.55, 0, 0.85 }, .fx = .{ 1.5, 0, 0 } } },
    .{ .t = 0.26, .e = .out, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .chest = .{ -0.04, 0, 0.46 }, .hand_r = .{ 0.44, 0.06, -0.26 }, .weapon = .{ -1.55, 0, 1.15 } } },
    .{ .t = 0.60, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.12, -0.14, 0 }, .spine = .{ -0.26, 0, 0.12 }, .chest = .{ -0.20, 0, 0.20 }, .head = .{ 0.32, 0, -0.20 }, .hand_r = .{ 0.64, -0.04, -0.06 }, .weapon = .{ -1.57, 0, 0 }, .hand_l = .{ -0.26, -0.04, -0.32 }, .foot_r = .{ -0.34, 0.22, 0.12 }, .foot_l = .{ 0.28, 0.14, -0.12 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.55, .e = .io, .p = .{ .chest = .{ 0.04, 0, -0.28 }, .head = .{ 0.06, 0, 0.30 }, .hand_r = .{ 0.36, 0.14, 0.02 }, .weapon = .{ 0.0, 0, 0 }, .hand_l = .{ -0.14, -0.10, -0.30 } } },
    .{ .t = 1.15, .e = .io, .p = .{ .chest = .{ 0.02, 0, 0.12 }, .head = .{ 0.04, 0, -0.18 }, .hand_r = .{ 0.44, -0.04, -0.04 }, .weapon = .{ -1.45, 0, 0.18 }, .hand_l = .{ -0.14, -0.12, -0.28 } } },
    .{ .t = 1.80, .e = .io, .p = stance },
} };

/// Looping recall: formal upright duelist salute, rapier held vertical before visor, dignified breath.
const recall_base: rig.Pose = .{
    .hip = .{ 0, -0.08, 0 },
    .hip_r = .{ 0, 0, 0.22 },
    .spine = .{ 0.02, 0, -0.10 },
    .chest = .{ 0.06, 0, -0.16 },
    .head = .{ -0.04, 0, 0.16 },
    .hand_r = .{ 0.36, 0.18, 0.02 },
    .weapon = .{ 0.0, 0, 0 },
    .hand_l = .{ -0.12, -0.12, -0.28 },
};
pub const recall: Clip = .{ .hit = 0, .blend_in = 0.22, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = recall_base },
    .{ .t = 1.1, .e = .io, .p = .{ .hip = .{ 0, -0.06, 0 }, .hip_r = .{ 0, 0, 0.22 }, .spine = .{ 0.06, 0, -0.10 }, .chest = .{ 0.10, 0, -0.16 }, .head = .{ -0.08, 0, 0.16 }, .hand_r = .{ 0.36, 0.21, 0.02 }, .weapon = .{ 0.0, 0, 0 }, .hand_l = .{ -0.12, -0.10, -0.28 } } },
    .{ .t = 2.2, .e = .io, .p = recall_base },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .hip = .{ -0.04, -0.08, 0 }, .spine = .{ 0.20, 0, -0.10 }, .chest = .{ 0.20, 0, -0.12 }, .hand_r = .{ 0.14, -0.22, 0.32 }, .weapon = .{ -1.2, 0.3, 0 }, .hand_l = .{ 0.04, -0.22, -0.34 } } },
    .{ .t = 0.52, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .weapon = .{ -1.6, 0.2, 0 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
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
    .lean = 0.08,
    .weapon_tip = .{ 0, 1.06, 0 },
    .gait = .{ .stride_k = 0.98, .stance = 0.55, .width = 0.55, .lift = 0.8, .drop = 0.6, .sway = 1.4, .bounce = 0.02, .torso_pitch = 0.02, .hand_r = .{ 0.22, -0.26, 0.14 }, .hand_l = .{ -0.10, -0.20, -0.28 }, .weapon = .{ -1.92, 0.12, -0.16 } },
};

comptime {
    const def = data.hero(.glint);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
