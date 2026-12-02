//! 隙 key poses. Timing and intent: docs/heroes.md#ash. Seconds; `hit` must equal the ability's windup (checked below).
//! Character in motion: crouch first, then spring, like a bird leaving a branch. Never two beats at the same tempo.
const rig = @import("rig.zig");
const data = @import("sim/data.zig");
const Clip = rig.Clip;

/// Reverse grip at rest: the blade lies back along the right forearm, tip past the hip; weight forward.
const stance: rig.Pose = .{ .hip = .{ 0.02, -0.08, 0 }, .spine = .{ -0.06, 0, 0 }, .chest = .{ -0.05, 0, -0.06 }, .head = .{ 0.10, 0.04, -0.06 }, .hand_r = .{ 0.24, -0.38, 0.10 }, .weapon = .{ 2.35, 0.10, 0.05 }, .hand_l = .{ 0.06, -0.42, -0.14 } };

/// Rising cut: blade dragged low behind, then up across the body from right hip to left shoulder.
pub const attack_a: Clip = .{ .hit = 0.22, .blend_out = 0.16, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ -0.04, -0.14, 0.03 }, .hip_r = .{ 0, 0, -0.32 }, .spine = .{ -0.10, 0, -0.30 }, .chest = .{ -0.10, 0, -0.42 }, .head = .{ 0.10, 0, 0.55 }, .hand_r = .{ -0.18, -0.36, 0.30 }, .weapon = .{ 2.5, 0.5, 0 }, .hand_l = .{ 0.36, -0.20, 0.00 }, .foot_r = .{ -0.20, 0.10, 0.16 }, .foot_l = .{ 0.24, 0.10, -0.16 } } },
    .{ .t = 0.17, .e = .io, .p = .{ .hip = .{ -0.05, -0.15, 0.03 }, .hip_r = .{ 0, 0, -0.34 }, .spine = .{ -0.12, 0, -0.32 }, .chest = .{ -0.10, 0, -0.44 }, .head = .{ 0.10, 0, 0.58 }, .hand_r = .{ -0.20, -0.38, 0.32 }, .weapon = .{ 2.55, 0.52, 0 }, .hand_l = .{ 0.36, -0.20, 0.02 }, .foot_r = .{ -0.20, 0.10, 0.16 }, .foot_l = .{ 0.24, 0.10, -0.16 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.08, -0.05, -0.02 }, .hip_r = .{ -0.06, 0, 0.32 }, .spine = .{ 0.02, 0, 0.30 }, .chest = .{ 0.08, 0, 0.44 }, .head = .{ 0.06, 0, -0.46 }, .hand_r = .{ 0.42, 0.10, -0.20 }, .weapon = .{ -0.75, 0.25, 0.65 }, .hand_l = .{ -0.04, -0.36, -0.22 }, .foot_r = .{ -0.18, 0.10, 0.16 }, .foot_l = .{ 0.28, 0.10, -0.16 }, .toe = .{ -0.3, 0, 0 } } },
    .{ .t = 0.32, .e = .out, .p = .{ .hip = .{ 0.08, -0.05, -0.03 }, .hip_r = .{ -0.06, 0, 0.36 }, .spine = .{ 0.04, 0, 0.32 }, .chest = .{ 0.10, 0, 0.46 }, .head = .{ 0.04, 0, -0.55 }, .hand_r = .{ 0.24, 0.20, -0.34 }, .weapon = .{ -0.2, 0.3, 1.0 }, .hand_l = .{ -0.08, -0.36, -0.22 }, .foot_r = .{ -0.18, 0.10, 0.16 }, .foot_l = .{ 0.28, 0.10, -0.16 }, .toe = .{ -0.35, 0, 0 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };
/// Back-cut: the wrist turns over and the blade comes back the other way, low and flat.
pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ -0.02, -0.10, -0.02 }, .hip_r = .{ 0, 0, 0.32 }, .spine = .{ -0.04, 0, 0.30 }, .chest = .{ -0.02, 0, 0.42 }, .head = .{ 0.10, 0, -0.40 }, .hand_r = .{ 0.10, -0.12, -0.30 }, .weapon = .{ -1.40, 0.15, 1.30 }, .hand_l = .{ 0.30, -0.30, -0.10 } } },
    .{ .t = 0.17, .e = .io, .p = .{ .hip = .{ -0.02, -0.11, -0.02 }, .hip_r = .{ 0, 0, 0.34 }, .spine = .{ -0.05, 0, 0.32 }, .chest = .{ -0.02, 0, 0.44 }, .head = .{ 0.10, 0, -0.42 }, .hand_r = .{ 0.08, -0.12, -0.32 }, .weapon = .{ -1.45, 0.15, 1.35 }, .hand_l = .{ 0.30, -0.30, -0.10 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.10, -0.12, 0.02 }, .hip_r = .{ -0.08, 0, -0.34 }, .spine = .{ -0.14, 0, -0.30 }, .chest = .{ -0.12, 0, -0.42 }, .head = .{ 0.20, 0, 0.45 }, .hand_r = .{ 0.38, -0.26, 0.34 }, .weapon = .{ -1.55, 0.08, -1.05 }, .hand_l = .{ 0.10, -0.40, -0.24 }, .foot_r = .{ -0.22, 0.10, 0.17 }, .foot_l = .{ 0.30, 0.10, -0.15 }, .toe = .{ -0.3, 0, 0 } } },
    .{ .t = 0.34, .e = .out, .p = .{ .hip = .{ 0.10, -0.12, 0.03 }, .hip_r = .{ -0.08, 0, -0.40 }, .spine = .{ -0.14, 0, -0.34 }, .chest = .{ -0.12, 0, -0.46 }, .head = .{ 0.20, 0, 0.55 }, .hand_r = .{ 0.22, -0.34, 0.40 }, .weapon = .{ -1.85, 0.1, -1.45 }, .hand_l = .{ 0.10, -0.40, -0.24 }, .foot_r = .{ -0.22, 0.10, 0.17 }, .foot_l = .{ 0.30, 0.10, -0.15 }, .toe = .{ -0.35, 0, 0 } } },
    .{ .t = 0.68, .e = .io, .p = stance },
} };

/// Q 开刃: instant. The flat of the blade drawn across the left palm, then the edge snapped forward.
pub const q: Clip = .{ .hit = 0, .blend_in = 0.03, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.08, .e = .out, .p = .{ .hip = .{ 0.0, -0.11, 0 }, .chest = .{ -0.10, 0, 0.22 }, .head = .{ 0.28, 0, 0.12 }, .hand_r = .{ 0.28, -0.10, -0.06 }, .weapon = .{ -1.42, 0.1, 0.85 }, .hand_l = .{ 0.34, -0.12, 0.02 } } },
    .{ .t = 0.16, .e = .in, .p = .{ .hip = .{ 0.03, -0.08, 0 }, .chest = .{ -0.06, 0, -0.10 }, .head = .{ 0.12, 0, -0.10 }, .hand_r = .{ 0.42, -0.18, 0.18 }, .weapon = .{ -1.55, 0.0, -0.25 }, .hand_l = .{ 0.06, -0.40, -0.16 }, .fx = .{ 0.6, 0, 0 } } },
    .{ .t = 0.26, .e = .out, .p = .{ .hip = .{ 0.03, -0.08, 0 }, .chest = .{ -0.06, 0, -0.12 }, .head = .{ 0.10, 0, -0.10 }, .hand_r = .{ 0.38, -0.20, 0.22 }, .weapon = .{ -1.62, 0.0, -0.40 }, .hand_l = .{ 0.04, -0.42, -0.18 } } },
    .{ .t = 0.46, .e = .io, .p = stance },
} };

/// W 回风: sink and coil the shoulders left, hold briefly, then unwind through one whole turn at the hit.
pub const w: Clip = .{ .hit = 0.18, .blend_out = 0.2, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.11, .e = .out, .p = .{ .hip = .{ -0.02, -0.20, 0 }, .hip_r = .{ 0, 0, 0.42 }, .spine = .{ -0.18, 0, 0.38 }, .chest = .{ -0.14, 0, 0.52 }, .head = .{ 0.24, 0, -0.50 }, .hand_r = .{ 0.10, -0.20, -0.36 }, .weapon = .{ -1.35, 0.2, 1.60 }, .hand_l = .{ 0.30, -0.30, 0.10 }, .foot_r = .{ -0.20, 0.10, 0.22 }, .foot_l = .{ 0.22, 0.10, -0.22 } } },
    .{ .t = 0.13, .e = .io, .p = .{ .hip = .{ -0.02, -0.21, 0 }, .hip_r = .{ 0, 0, 0.44 }, .spine = .{ -0.18, 0, 0.40 }, .chest = .{ -0.14, 0, 0.54 }, .head = .{ 0.24, 0, -0.52 }, .hand_r = .{ 0.08, -0.20, -0.38 }, .weapon = .{ -1.38, 0.2, 1.65 }, .hand_l = .{ 0.30, -0.30, 0.10 }, .foot_r = .{ -0.20, 0.10, 0.22 }, .foot_l = .{ 0.22, 0.10, -0.22 } } },
    .{ .t = 0.18, .e = .in, .p = .{ .hip = .{ 0.0, -0.22, 0 }, .hip_r = .{ 0, 0, -0.58 }, .spine = .{ -0.20, 0, -0.42 }, .chest = .{ -0.14, 0, -0.62 }, .head = .{ 0.24, 0, 0.60 }, .hand_r = .{ 0.10, -0.26, 0.46 }, .weapon = .{ -1.55, 0.0, -1.65 }, .hand_l = .{ -0.10, -0.30, -0.30 }, .foot_r = .{ -0.20, 0.10, 0.22 }, .foot_l = .{ 0.22, 0.10, -0.22 }, .toe = .{ -0.4, -0.2, 0 } } },
    .{ .t = 0.30, .e = .out, .p = .{ .hip = .{ 0.0, -0.18, 0 }, .hip_r = .{ 0, 0, -0.70 }, .spine = .{ -0.16, 0, -0.46 }, .chest = .{ -0.10, 0, -0.64 }, .head = .{ 0.20, 0, 0.66 }, .hand_r = .{ -0.10, -0.26, 0.40 }, .weapon = .{ -1.85, 0.0, -2.4 }, .hand_l = .{ -0.10, -0.34, -0.30 }, .foot_r = .{ -0.20, 0.10, 0.22 }, .foot_l = .{ 0.22, 0.10, -0.22 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

/// E 借壁 and R 过林 start instantly; the perch below carries their windups.
pub const e: Clip = .{ .hit = 0, .blend_in = 0.02, .blend_out = 0.1, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .out, .p = perch },
} };
pub const r: Clip = .{ .hit = 0, .blend_in = 0.03, .blend_out = 0.12, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .out, .p = .{ .hip = .{ 0, -0.12, 0 }, .chest = .{ -0.04, 0, 0.10 }, .head = .{ -0.10, 0, 0.0 }, .hand_r = .{ 0.10, -0.30, 0.20 }, .weapon = .{ 2.5, 0.2, 0 }, .hand_l = .{ 0.40, 0.10, -0.10 } } },
    .{ .t = 0.30, .e = .io, .p = stance },
} };

/// Crouched on the side of a trunk or a wall, soles flat on it, the body nearly level, about to spring.
/// The animator turns the whole figure so the soles face the surface behind him.
pub const perch: rig.Pose = .{ .hip = .{ -0.12, -0.38, 0 }, .hip_r = .{ 0.10, 0, 0 }, .spine = .{ -0.30, 0, 0.06 }, .chest = .{ -0.26, 0, 0.10 }, .head = .{ 0.55, 0, -0.10 }, .hand_r = .{ 0.10, -0.20, 0.22 }, .weapon = .{ 2.10, 0.30, 0.18 }, .hand_l = .{ 0.30, -0.30, -0.10 }, .foot_r = .{ -0.22, 0.14, 0.13 }, .foot_l = .{ -0.02, 0.10, -0.14 }, .toe = .{ 0.45, 0.35, 0 } };
/// Flight: stretched out, blade trailing low behind the right hand.
pub const dash: rig.Pose = .{ .hip = .{ 0.06, -0.02, 0 }, .hip_r = .{ -0.30, 0, 0 }, .spine = .{ -0.40, 0, 0 }, .chest = .{ -0.30, 0, -0.10 }, .head = .{ 0.75, 0, 0.10 }, .hand_r = .{ -0.30, -0.24, 0.26 }, .weapon = .{ 1.9, 0.2, 0.2 }, .hand_l = .{ 0.10, -0.30, -0.24 }, .foot_r = .{ -0.40, 0.30, 0.12 }, .foot_l = .{ -0.20, 0.20, -0.12 }, .toe = .{ -0.9, -0.6, 0 } };

/// Stood still too long: he cannot. Weight shifts, a glance back over the shoulder, a flick of the blade and catch.
pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.45, .e = .io, .p = .{ .hip = .{ 0.0, -0.10, -0.03 }, .chest = .{ -0.04, 0, -0.32 }, .head = .{ 0.04, 0, -0.88 }, .hand_r = .{ 0.24, -0.38, 0.10 }, .weapon = .{ 2.35, 0.10, 0.05 }, .hand_l = .{ 0.06, -0.42, -0.14 } } },
    .{ .t = 0.95, .e = .out, .p = .{ .hip = .{ 0.02, -0.07, 0.02 }, .chest = .{ -0.04, 0, 0.14 }, .head = .{ 0.12, 0, 0.32 }, .hand_r = .{ 0.32, -0.22, 0.06 }, .weapon = .{ -0.45, 0.2, 0.35 }, .hand_l = .{ 0.06, -0.42, -0.14 } } },
    .{ .t = 1.25, .e = .snap, .p = .{ .hip = .{ 0.02, -0.08, 0.01 }, .chest = .{ -0.05, 0, 0.04 }, .head = .{ 0.10, 0, 0.10 }, .hand_r = .{ 0.26, -0.34, 0.10 }, .weapon = .{ 2.30, 0.12, 0.08 }, .hand_l = .{ 0.06, -0.42, -0.14 } } },
    .{ .t = 1.70, .e = .io, .p = stance },
} };
/// Looping recall crouch: balanced on tiptoes, reverse-grip blade laid across the knees.
const recall_base: rig.Pose = .{
    .hip = .{ 0.02, -0.32, 0 },
    .spine = .{ -0.10, 0, 0 },
    .chest = .{ -0.08, 0, -0.04 },
    .head = .{ 0.22, 0, 0 },
    .hand_r = .{ 0.26, -0.32, 0.08 },
    .weapon = .{ -1.55, 0.05, 1.35 },
    .hand_l = .{ 0.24, -0.30, -0.10 },
    .toe = .{ 0.25, 0.25, 0 },
};
pub const recall: Clip = .{ .hit = 0, .blend_in = 0.22, .blend_out = 0.22, .keys = &.{
    .{ .t = 0, .p = recall_base },
    .{ .t = 1.1, .e = .io, .p = .{ .hip = .{ 0.02, -0.30, 0 }, .spine = .{ -0.06, 0, 0 }, .chest = .{ -0.04, 0, -0.04 }, .head = .{ 0.16, 0, 0.04 }, .hand_r = .{ 0.26, -0.30, 0.08 }, .weapon = .{ -1.55, 0.05, 1.35 }, .hand_l = .{ 0.24, -0.28, -0.10 }, .toe = .{ 0.25, 0.25, 0 } } },
    .{ .t = 2.2, .e = .io, .p = recall_base },
} };
/// Falls forward the way he always leaned, and stays there.
pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ -0.06, 0.02, 0.0 }, .spine = .{ 0.30, 0, -0.10 }, .chest = .{ 0.30, 0, -0.10 }, .head = .{ -0.50, 0, 0.2 }, .hand_r = .{ -0.10, -0.10, 0.36 }, .weapon = .{ 1.2, 0.8, 0 }, .hand_l = .{ 0, -0.14, -0.36 } } },
    .{ .t = 0.50, .e = .in, .p = .{ .hip = .{ 0.06, -0.48, 0.0 }, .hip_r = .{ -0.2, 0, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.3, 0 }, .hand_r = .{ 0.30, -0.44, 0.12 }, .weapon = .{ -1.6, 0.3, 0 }, .hand_l = .{ 0.26, -0.48, -0.08 }, .foot_r = .{ -0.32, 0.10, 0.16 }, .foot_l = .{ 0.10, 0.10, -0.16 }, .toe = .{ -0.9, -0.5, 0 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0.0 }, .hip_r = .{ -0.2, 0, 0 }, .spine = .{ -0.62, 0, 0 }, .chest = .{ -0.52, 0.1, 0 }, .head = .{ 0.60, 0.32, 0 }, .hand_r = .{ 0.30, -0.46, 0.12 }, .weapon = .{ -1.6, 0.3, 0 }, .hand_l = .{ 0.26, -0.50, -0.08 }, .foot_r = .{ -0.32, 0.10, 0.16 }, .foot_l = .{ 0.10, 0.10, -0.16 }, .toe = .{ -0.9, -0.5, 0 } } },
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
    .perch = perch,
    .recall = &recall,
    .lean = 0.22,
    .weapon_tip = .{ 0, 1.14, 0 },
    .gait = .{ .stride_k = 1.08, .stance = 0.50, .width = 0.9, .lift = 0.6, .drop = 0.5, .sway = 0.6, .bounce = 0.01, .torso_pitch = -0.22, .hand_r = .{ 0.14, -0.38, 0.18 }, .hand_l = .{ 0.14, -0.36, -0.18 }, .weapon = .{ 2.25, 0.15, 0.12 } },
};

comptime {
    const def = data.hero(.ash);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
