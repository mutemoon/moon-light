//! 霆 key poses: 双持雷爪野兽压低重心奔袭与裂爪重扑（weapon/shield 严格顺从前臂击发朝向）。
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

const stance: rig.Pose = .{
    .hip = .{ 0.04, -0.12, 0 },
    .spine = .{ -0.12, 0, -0.06 },
    .chest = .{ -0.10, 0, -0.08 },
    .head = .{ 0.18, 0.02, 0.08 },
    .hand_r = .{ 0.34, -0.22, 0.22 },
    .weapon = .{ -1.45, 0.08, -0.18 },
    .hand_l = .{ 0.36, -0.20, -0.22 },
    .shield = .{ -1.45, -0.08, 0.18 },
    .foot_r = .{ -0.16, 0.10, 0.22 },
    .foot_l = .{ 0.22, 0.10, -0.22 },
};

pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.11, .e = .out, .p = .{ .chest = .{ -0.08, 0, -0.36 }, .hand_r = .{ 0.02, -0.12, 0.34 }, .weapon = .{ -1.55, 0.1, -0.4 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .chest = .{ -0.08, 0, -0.38 }, .hand_r = .{ 0.00, -0.12, 0.36 }, .weapon = .{ -1.55, 0.1, -0.45 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.10, -0.14, 0 }, .chest = .{ -0.14, 0, 0.42 }, .hand_r = .{ 0.56, -0.06, -0.12 }, .weapon = .{ -1.52, 0.0, 0.35 }, .hand_l = .{ 0.08, -0.28, -0.26 }, .shield = .{ -1.8, 0, 0.2 }, .foot_l = .{ 0.28, 0.10, -0.20 } } },
    .{ .t = 0.32, .e = .out, .p = .{ .hip = .{ 0.08, -0.12, 0 }, .chest = .{ -0.12, 0, 0.44 }, .hand_r = .{ 0.42, -0.06, -0.24 }, .weapon = .{ -1.50, 0, 0.65 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.11, .e = .out, .p = .{ .chest = .{ -0.08, 0, 0.36 }, .hand_l = .{ 0.02, -0.12, -0.34 }, .shield = .{ -1.55, -0.1, 0.4 } } },
    .{ .t = 0.15, .e = .io, .p = .{ .chest = .{ -0.08, 0, 0.38 }, .hand_l = .{ 0.00, -0.12, -0.36 }, .shield = .{ -1.55, -0.1, 0.45 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.10, -0.14, 0 }, .chest = .{ -0.14, 0, -0.42 }, .hand_l = .{ 0.56, -0.06, 0.12 }, .shield = .{ -1.52, 0.0, -0.35 }, .hand_r = .{ 0.08, -0.28, 0.26 }, .weapon = .{ -1.8, 0, -0.2 }, .foot_r = .{ -0.20, 0.10, 0.22 } } },
    .{ .t = 0.32, .e = .out, .p = .{ .hip = .{ 0.08, -0.12, 0 }, .chest = .{ -0.12, 0, -0.44 }, .hand_l = .{ 0.42, -0.06, 0.24 }, .shield = .{ -1.50, 0, -0.65 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

/// Q 奔雷 (hit 0): low wild beast drop into bounding predator sprint.
pub const q: Clip = .{ .hit = 0, .blend_in = 0.03, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ 0.12, -0.28, 0 }, .spine = .{ -0.40, 0, 0 }, .chest = .{ -0.34, 0, 0 }, .head = .{ 0.56, 0, 0 }, .hand_r = .{ 0.50, -0.44, 0.22 }, .weapon = .{ -1.6, 0, 0 }, .hand_l = .{ 0.50, -0.44, -0.22 }, .shield = .{ -1.6, 0, 0 }, .fx = .{ 1.5, 0, 0 } } },
    .{ .t = 0.52, .e = .io, .p = stance },
} };

/// W 重啮 (hit 0.14): double-clawed X-rend tear forward.
pub const w: Clip = .{ .hit = 0.14, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.08, .e = .out, .p = .{ .chest = .{ 0.06, 0, 0 }, .hand_r = .{ 0.20, 0.18, 0.36 }, .weapon = .{ -0.6, 0, -0.4 }, .hand_l = .{ 0.20, 0.18, -0.36 }, .shield = .{ -0.6, 0, 0.4 } } },
    .{ .t = 0.10, .e = .io, .p = .{ .chest = .{ 0.08, 0, 0 }, .hand_r = .{ 0.18, 0.20, 0.38 }, .weapon = .{ -0.5, 0, -0.45 }, .hand_l = .{ 0.18, 0.20, -0.38 }, .shield = .{ -0.5, 0, 0.45 } } },
    .{ .t = 0.14, .e = .in, .p = .{ .hip = .{ 0.12, -0.18, 0 }, .chest = .{ -0.24, 0, 0 }, .hand_r = .{ 0.54, -0.18, -0.06 }, .weapon = .{ -1.85, 0, 0.45 }, .hand_l = .{ 0.54, -0.18, 0.06 }, .shield = .{ -1.85, 0, -0.45 }, .foot_l = .{ 0.28, 0.10, -0.22 } } },
    .{ .t = 0.26, .e = .out, .p = .{ .hip = .{ 0.10, -0.16, 0 }, .hand_r = .{ 0.44, -0.22, -0.12 }, .hand_l = .{ 0.44, -0.22, 0.12 } } },
    .{ .t = 0.56, .e = .io, .p = stance },
} };

/// W2 狂噬 (kit .volibear_w seg==1): ferocious lunging maul bite on marked prey.
pub const w_bite: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = w.sample(0.10) },
    .{ .t = 0.08, .e = .snap, .p = .{ .hip = .{ 0.16, -0.20, 0 }, .spine = .{ -0.30, 0, 0 }, .chest = .{ -0.28, 0, 0 }, .head = .{ -0.22, 0, 0 }, .hand_r = .{ 0.60, -0.14, -0.10 }, .weapon = .{ -1.85, 0, 0.6 }, .hand_l = .{ 0.60, -0.14, 0.10 }, .shield = .{ -1.85, 0, -0.6 }, .fx = .{ 1.8, 0, 0 } } },
    .{ .t = 0.22, .e = .out, .p = .{ .hip = .{ 0.12, -0.16, 0 }, .hand_r = .{ 0.48, -0.22, -0.14 }, .hand_l = .{ 0.48, -0.22, 0.14 } } },
    .{ .t = 0.48, .e = .io, .p = stance },
} };

/// E 落霆 (hit 0.12): skyward thunder roar summon.
pub const e: Clip = .{ .hit = 0.12, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .in, .p = .{ .spine = .{ 0.24, 0, 0 }, .chest = .{ 0.28, 0, 0 }, .head = .{ -0.36, 0, 0 }, .hand_r = .{ 0.18, 0.38, 0.34 }, .weapon = .{ 0.0, 0, -0.3 }, .hand_l = .{ 0.18, 0.38, -0.34 }, .shield = .{ 0.0, 0, 0.3 }, .fx = .{ 1.5, 0, 0 } } },
    .{ .t = 0.24, .e = .out, .p = .{ .spine = .{ 0.20, 0, 0 }, .chest = .{ 0.24, 0, 0 }, .head = .{ -0.30, 0, 0 }, .hand_r = .{ 0.18, 0.34, 0.34 }, .hand_l = .{ 0.18, 0.34, -0.34 } } },
    .{ .t = 0.54, .e = .io, .p = stance },
} };

/// R 天倾 (hit 0.15): colossal leap then cataclysmic two-claw ground slam.
pub const r: Clip = .{ .hit = 0.15, .blend_in = 0.03, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .out, .p = .{ .hip = .{ 0, 0.42, 0 }, .spine = .{ 0.22, 0, 0 }, .chest = .{ 0.24, 0, 0 }, .hand_r = .{ 0.22, 0.46, 0.26 }, .weapon = .{ -0.2, 0, 0 }, .hand_l = .{ 0.22, 0.46, -0.26 }, .shield = .{ -0.2, 0, 0 }, .foot_r = .{ -0.18, 0.44, 0.20 }, .foot_l = .{ 0.18, 0.46, -0.20 }, .fx = .{ 1.4, 0, 0 } } },
    .{ .t = 0.15, .e = .in, .p = .{ .hip = .{ 0.14, -0.30, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.36, 0, 0 }, .head = .{ 0.38, 0, 0 }, .hand_r = .{ 0.52, -0.44, 0.18 }, .weapon = .{ -2.5, 0, 0 }, .hand_l = .{ 0.52, -0.44, -0.18 }, .shield = .{ -2.5, 0, 0 }, .foot_r = .{ -0.24, 0.10, 0.24 }, .foot_l = .{ 0.28, 0.10, -0.24 }, .fx = .{ 2.0, 0, 0 } } },
    .{ .t = 0.32, .e = .out, .p = .{ .hip = .{ 0.12, -0.26, 0 }, .spine = .{ -0.32, 0, 0 }, .hand_r = .{ 0.48, -0.42, 0.18 }, .hand_l = .{ 0.48, -0.42, -0.18 } } },
    .{ .t = 0.74, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.12, -0.22, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.32, 0, 0 }, .head = .{ 0.56, 0, 0 }, .hand_r = .{ 0.44, -0.36, 0.24 }, .weapon = .{ -1.6, 0, 0 }, .hand_l = .{ 0.44, -0.36, -0.24 }, .shield = .{ -1.6, 0, 0 } };

pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.55, .e = .io, .p = .{ .spine = .{ 0.12, 0, 0 }, .chest = .{ 0.16, 0, 0 }, .head = .{ -0.18, 0, 0 }, .hand_r = .{ 0.28, -0.02, 0.34 }, .weapon = .{ -0.4, 0, -0.2 }, .hand_l = .{ 0.28, -0.02, -0.34 }, .shield = .{ -0.4, 0, 0.2 }, .fx = .{ 0.8, 0, 0 } } },
    .{ .t = 1.25, .e = .io, .p = .{ .hip = .{ 0.04, -0.16, 0 }, .chest = .{ -0.14, 0, 0 }, .hand_r = .{ 0.38, -0.18, 0.12 }, .weapon = .{ -1.4, 0, 0.3 }, .hand_l = .{ 0.38, -0.18, -0.12 }, .shield = .{ -1.4, 0, -0.3 } } },
    .{ .t = 2.00, .e = .io, .p = stance },
} };

/// Looping recall: crouched thunder-channeling beast stance, claws crackling skyward.
const recall_base: rig.Pose = .{
    .hip = .{ 0.04, -0.20, 0 },
    .spine = .{ -0.08, 0, 0 },
    .chest = .{ -0.04, 0, 0 },
    .head = .{ -0.08, 0, 0 },
    .hand_r = .{ 0.22, 0.12, 0.32 },
    .weapon = .{ -0.4, 0, -0.2 },
    .hand_l = .{ 0.22, 0.12, -0.32 },
    .shield = .{ -0.4, 0, 0.2 },
};
pub const recall: Clip = .{ .hit = 0, .blend_in = 0.22, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = recall_base },
    .{ .t = 1.1, .e = .io, .p = .{ .hip = .{ 0.04, -0.17, 0 }, .spine = .{ 0.04, 0, 0 }, .chest = .{ 0.08, 0, 0 }, .head = .{ -0.18, 0, 0 }, .hand_r = .{ 0.20, 0.20, 0.34 }, .weapon = .{ -0.2, 0, -0.2 }, .hand_l = .{ 0.20, 0.20, -0.34 }, .shield = .{ -0.2, 0, 0.2 }, .fx = .{ 1.2, 0, 0 } } },
    .{ .t = 2.2, .e = .io, .p = recall_base },
} };

pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .spine = .{ 0.22, 0, -0.10 }, .chest = .{ 0.22, 0, -0.10 } } },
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
    .lean = 0.20,
    .weapon_tip = .{ 0.06, 0.35, 0 },
    .offhand_tip = .{ 0.06, 0.30, 0 },
    .dual_trail = true,
    .gait = .{ .stride_k = 1.0, .stance = 0.50, .width = 1.4, .lift = 1.2, .drop = 1.4, .sway = 0.8, .bounce = 0.06, .swing_r = 0.18, .swing_l = 0.18, .torso_pitch = -0.34, .hand_r = .{ 0.38, -0.30, 0.26 }, .hand_l = .{ 0.38, -0.30, -0.26 }, .weapon = .{ -1.55, 0.08, -0.18 }, .shield = .{ -1.55, -0.08, 0.18 } },
};

comptime {
    const def = data.hero(.volibear);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
