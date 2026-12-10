//! 翎 key poses: 瓷羽双刃舞姿，含背悬六片瓷羽（shell0..5）伴叠层舒展的灵动节拍。
//! Keep stance.weapon / stance.shield on same positive rz side as gait to avoid walk slerp flips.
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0, -0.05, 0 },
    .spine = .{ -0.02, 0, 0.06 },
    .chest = .{ 0.02, 0, 0.10 },
    .head = .{ 0.04, 0.05, -0.10 },
    .hand_r = .{ 0.24, -0.24, 0.24 },
    .weapon = .{ 2.10, 0.15, -0.30 },
    .hand_l = .{ 0.20, -0.26, -0.24 },
    .shield = .{ 2.10, -0.15, 0.30 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .chest = .{ -0.02, 0, -0.36 }, .hand_r = .{ 0.02, -0.22, 0.34 }, .weapon = .{ 1.55, 0.2, -0.7 }, .hand_l = .{ 0.24, -0.18, 0.02 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .chest = .{ -0.02, 0, -0.38 }, .hand_r = .{ 0.00, -0.22, 0.36 }, .weapon = .{ 1.58, 0.2, -0.75 }, .hand_l = .{ 0.24, -0.18, 0.02 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.06, 0 }, .chest = .{ 0.04, 0, 0.42 }, .hand_r = .{ 0.44, -0.06, -0.24 }, .weapon = .{ -1.45, 0.15, 0.95 }, .hand_l = .{ 0.02, -0.30, -0.32 }, .foot_l = .{ 0.26, 0.10, -0.16 } } },
    .{ .t = 0.32, .e = .out, .p = .{ .hip = .{ 0.07, -0.05, 0 }, .chest = .{ 0.04, 0, 0.46 }, .hand_r = .{ 0.28, -0.06, -0.34 }, .weapon = .{ -1.40, 0.15, 1.35 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = .{ .chest = .{ -0.02, 0, 0.34 }, .hand_l = .{ 0.04, -0.22, -0.36 }, .shield = .{ 1.55, -0.2, 0.7 }, .hand_r = .{ 0.20, -0.22, 0.12 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .chest = .{ -0.02, 0, 0.36 }, .hand_l = .{ 0.02, -0.22, -0.38 }, .shield = .{ 1.58, -0.2, 0.75 }, .hand_r = .{ 0.20, -0.22, 0.12 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.06, 0 }, .chest = .{ 0.04, 0, -0.40 }, .hand_l = .{ 0.44, -0.06, 0.22 }, .shield = .{ -1.45, -0.15, -0.95 }, .hand_r = .{ 0.04, -0.30, 0.32 }, .foot_r = .{ -0.20, 0.10, 0.16 } } },
    .{ .t = 0.32, .e = .out, .p = .{ .hip = .{ 0.07, -0.05, 0 }, .chest = .{ 0.04, 0, -0.44 }, .hand_l = .{ 0.28, -0.06, 0.32 }, .shield = .{ -1.40, -0.15, -1.35 } } },
    .{ .t = 0.58, .e = .io, .p = stance },
} };

/// Q 掠瓷 (hit 0.10): swift dancing lunge with scissor twin feather-daggers sweeping outward.
pub const q: Clip = .{ .hit = 0.10, .blend_in = 0.03, .blend_out = 0.14, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .in, .p = .{ .hip = .{ 0.12, -0.14, 0 }, .spine = .{ -0.22, 0, 0.16 }, .chest = .{ -0.16, 0, 0.26 }, .hand_r = .{ 0.50, -0.10, 0.28 }, .weapon = .{ -1.48, 0.1, -0.45 }, .hand_l = .{ 0.42, -0.10, -0.30 }, .shield = .{ -1.48, -0.1, 0.45 }, .foot_l = .{ 0.30, 0.10, -0.16 }, .foot_r = .{ -0.24, 0.10, 0.16 } } },
    .{ .t = 0.22, .e = .out, .p = .{ .hip = .{ 0.08, -0.10, 0 }, .hand_r = .{ 0.32, -0.14, 0.34 }, .weapon = .{ 2.1, 0.1, -0.2 }, .hand_l = .{ 0.24, -0.16, -0.34 }, .shield = .{ 2.1, -0.1, 0.2 } } },
    .{ .t = 0.46, .e = .io, .p = stance },
} };

/// W 敛屏 (hit 0): arms cross defensively over chest while charging, plumes flaring.
pub const w: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ 0, -0.10, 0 }, .chest = .{ -0.06, 0, 0 }, .hand_r = .{ 0.34, 0.02, -0.12 }, .weapon = .{ 0.1, 0, 0.4 }, .hand_l = .{ 0.34, 0.02, 0.12 }, .shield = .{ 0.1, 0, -0.4 }, .fx = .{ 1, 0, 0.85 } } },
    .{ .t = 1.85, .e = .linear, .p = .{ .hip = .{ 0, -0.10, 0 }, .chest = .{ -0.06, 0, 0 }, .hand_r = .{ 0.34, 0.02, -0.12 }, .weapon = .{ 0.1, 0, 0.4 }, .hand_l = .{ 0.34, 0.02, 0.12 }, .shield = .{ 0.1, 0, -0.4 }, .fx = .{ 1.3, 0, 0.95 } } },
    .{ .t = 2.05, .e = .io, .p = stance },
} };

/// W 释放横扫 (kit .irelia_w): explosive outward twin-arm porcelain blast.
pub const w_rel: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = w.sample(0.3) },
    .{ .t = 0.09, .e = .snap, .p = .{ .hip = .{ 0.10, -0.12, 0 }, .chest = .{ 0.08, 0, 0 }, .hand_r = .{ 0.44, 0.04, 0.44 }, .weapon = .{ -1.50, 0, -0.80 }, .hand_l = .{ 0.44, 0.04, -0.44 }, .shield = .{ -1.50, 0, 0.80 }, .fx = .{ 1.5, 0, 1.0 } } },
    .{ .t = 0.22, .e = .out, .p = .{ .hip = .{ 0.06, -0.08, 0 }, .hand_r = .{ 0.32, -0.04, 0.48 }, .weapon = .{ -1.50, 0, -1.0 }, .hand_l = .{ 0.32, -0.04, -0.48 }, .shield = .{ -1.50, 0, 1.0 } } },
    .{ .t = 0.45, .e = .io, .p = stance },
} };

/// E1 双引投放 (hit 0.08): graceful outward fling.
pub const e: Clip = .{ .hit = 0.08, .blend_in = 0.03, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.08, .e = .in, .p = .{ .chest = .{ 0.08, 0, 0 }, .hand_r = .{ 0.34, 0.02, 0.42 }, .weapon = .{ -1.4, 0, -0.5 }, .hand_l = .{ 0.34, 0.02, -0.42 }, .shield = .{ -1.4, 0, 0.5 } } },
    .{ .t = 0.44, .e = .io, .p = stance },
} };

/// E2 双引拉丝 (kit .irelia_e seg==1): sharp inward scissor snap.
pub const e2: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = e.sample(0.08) },
    .{ .t = 0.09, .e = .snap, .p = .{ .hip = .{ 0.04, -0.12, 0 }, .chest = .{ -0.06, 0, 0 }, .hand_r = .{ 0.40, 0.02, -0.14 }, .weapon = .{ -1.45, 0, 0.6 }, .hand_l = .{ 0.40, 0.02, 0.14 }, .shield = .{ -1.45, 0, -0.6 }, .fx = .{ 1.2, 0, 0.9 } } },
    .{ .t = 0.42, .e = .io, .p = stance },
} };

/// R 千片阵 (hit 0.22): airborne dancer leap unfolding the porcelain storm.
pub const r: Clip = .{ .hit = 0.22, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ 0.04, 0.24, 0 }, .spine = .{ 0.14, 0, -0.14 }, .chest = .{ 0.18, 0, -0.20 }, .hand_r = .{ 0.24, 0.28, 0.26 }, .weapon = .{ -0.4, 0, 0 }, .hand_l = .{ 0.24, 0.28, -0.26 }, .shield = .{ -0.4, 0, 0 }, .foot_r = .{ -0.18, 0.32, 0.16 }, .foot_l = .{ 0.16, 0.34, -0.16 }, .fx = .{ 1.3, 0, 1 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, 0.14, 0 }, .spine = .{ -0.10, 0, 0.18 }, .chest = .{ 0.04, 0, 0.24 }, .hand_r = .{ 0.52, 0.06, 0.44 }, .weapon = .{ -1.5, 0, -0.5 }, .hand_l = .{ 0.36, 0.10, -0.44 }, .shield = .{ -1.5, 0, 0.5 }, .fx = .{ 1.5, 0, 1 } } },
    .{ .t = 0.72, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.10, -0.12, 0 }, .spine = .{ -0.28, 0, 0 }, .chest = .{ -0.22, 0, 0.12 }, .head = .{ 0.36, 0, -0.12 }, .hand_r = .{ -0.18, -0.28, 0.34 }, .weapon = .{ 2.1, 0.1, -0.2 }, .hand_l = .{ -0.18, -0.28, -0.34 }, .shield = .{ 2.1, -0.1, 0.2 }, .foot_r = .{ -0.32, 0.22, 0.12 }, .foot_l = .{ 0.20, 0.16, -0.12 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.55, .e = .io, .p = .{ .chest = .{ 0.06, 0, 0.28 }, .head = .{ 0.04, 0, -0.30 }, .hand_r = .{ 0.24, 0.16, 0.32 }, .weapon = .{ 0.3, 0, -0.2 }, .hand_l = .{ 0.28, -0.16, -0.20 }, .fx = .{ 0.4, 0, 0.6 } } },
    .{ .t = 1.25, .e = .io, .p = .{ .chest = .{ 0.04, 0, -0.24 }, .head = .{ 0.04, 0, 0.26 }, .hand_l = .{ 0.24, 0.14, -0.30 }, .shield = .{ 0.3, 0, 0.2 }, .hand_r = .{ 0.26, -0.18, 0.22 }, .fx = .{ 0.5, 0, 0.8 } } },
    .{ .t = 1.90, .e = .io, .p = stance },
} };

/// Looping recall: poised dancer crane pose, arms arched overhead framing fanned porcelain feathers.
const recall_base: rig.Pose = .{
    .hip = .{ 0, -0.04, 0 },
    .spine = .{ 0.04, 0, 0.04 },
    .chest = .{ 0.08, 0, 0.06 },
    .head = .{ -0.06, 0, -0.08 },
    .hand_r = .{ 0.22, 0.26, 0.22 },
    .weapon = .{ 0.4, 0.1, -0.2 },
    .hand_l = .{ 0.22, 0.26, -0.22 },
    .shield = .{ 0.4, -0.1, 0.2 },
    .foot_r = .{ -0.08, 0.28, 0.16 },
    .fx = .{ 0.7, 0, 1.0 },
};
pub const recall: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.25, .keys = &.{
    .{ .t = 0, .p = recall_base },
    .{ .t = 1.2, .e = .io, .p = .{ .hip = .{ 0, 0.02, 0 }, .spine = .{ 0.08, 0, -0.04 }, .chest = .{ 0.12, 0, -0.06 }, .head = .{ -0.10, 0, 0.08 }, .hand_r = .{ 0.20, 0.30, 0.24 }, .weapon = .{ 0.25, 0.1, -0.25 }, .hand_l = .{ 0.20, 0.30, -0.24 }, .shield = .{ 0.25, -0.1, 0.25 }, .foot_r = .{ -0.08, 0.32, 0.16 }, .fx = .{ 1.1, 0, 1.0 } } },
    .{ .t = 2.4, .e = .io, .p = recall_base },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .hip = .{ -0.04, -0.08, 0 }, .spine = .{ 0.20, 0, 0.12 }, .chest = .{ 0.20, 0, 0.12 }, .hand_r = .{ 0.08, -0.20, 0.34 }, .hand_l = .{ 0.08, -0.20, -0.34 } } },
    .{ .t = 0.52, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 }, .hand_r = .{ 0.30, -0.48, 0.16 }, .hand_l = .{ 0.26, -0.50, -0.14 } } },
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
    .lean = 0.10,
    .weapon_tip = .{ 0, 0.56, 0 },
    .offhand_tip = .{ 0, 0.49, 0 },
    .dual_trail = true,
    .gait = .{ .stride_k = 0.68, .stance = 0.44, .width = 0.7, .lift = 1.3, .drop = 0.5, .sway = 1.9, .bounce = 0.08, .torso_pitch = -0.06, .hand_r = .{ 0.06, -0.30, 0.28 }, .hand_l = .{ 0.06, -0.30, -0.28 }, .weapon = .{ 2.25, 0.15, -0.25 }, .shield = .{ 2.25, -0.15, 0.25 } },
};

comptime {
    const def = data.hero(.irelia);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
