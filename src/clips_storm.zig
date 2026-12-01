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
    .{ .t = 0.14, .e = .io, .p = .{ .chest = .{ -0.08, 0, -0.38 }, .hand_r = .{ 0.02, -0.12, 0.34 }, .weapon = .{ -1.55, 0.1, -0.4 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.10, -0.14, 0 }, .chest = .{ -0.14, 0, 0.42 }, .hand_r = .{ 0.56, -0.06, -0.12 }, .weapon = .{ -1.52, 0.0, 0.3 }, .hand_l = .{ 0.08, -0.28, -0.26 }, .shield = .{ -1.8, 0, 0.2 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

pub const attack_b: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.14, .e = .io, .p = .{ .chest = .{ -0.08, 0, 0.38 }, .hand_l = .{ 0.02, -0.12, -0.34 }, .shield = .{ -1.55, -0.1, 0.4 } } },
    .{ .t = 0.22, .e = .in, .p = .{ .hip = .{ 0.10, -0.14, 0 }, .chest = .{ -0.14, 0, -0.42 }, .hand_l = .{ 0.56, -0.06, 0.12 }, .shield = .{ -1.52, 0.0, -0.3 }, .hand_r = .{ 0.08, -0.28, 0.26 }, .weapon = .{ -1.8, 0, -0.2 } } },
    .{ .t = 0.62, .e = .io, .p = stance },
} };

/// Q 奔雷 (hit 0): low wild beast drop into bounding sprint.
pub const q: Clip = .{ .hit = 0, .blend_in = 0.03, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ 0.10, -0.26, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.32, 0, 0 }, .head = .{ 0.54, 0, 0 }, .hand_r = .{ 0.48, -0.44, 0.22 }, .weapon = .{ -1.6, 0, 0 }, .hand_l = .{ 0.48, -0.44, -0.22 }, .shield = .{ -1.6, 0, 0 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.52, .e = .io, .p = stance },
} };

/// W 重啮 (hit 0.14): double-clawed X-rend tear forward.
pub const w: Clip = .{ .hit = 0.14, .blend_out = 0.18, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.09, .e = .io, .p = .{ .chest = .{ 0.06, 0, 0 }, .hand_r = .{ 0.20, 0.18, 0.36 }, .weapon = .{ -0.6, 0, -0.4 }, .hand_l = .{ 0.20, 0.18, -0.36 }, .shield = .{ -0.6, 0, 0.4 } } },
    .{ .t = 0.14, .e = .in, .p = .{ .hip = .{ 0.12, -0.18, 0 }, .chest = .{ -0.24, 0, 0 }, .hand_r = .{ 0.54, -0.18, -0.06 }, .weapon = .{ -1.85, 0, 0.4 }, .hand_l = .{ 0.54, -0.18, 0.06 }, .shield = .{ -1.85, 0, -0.4 } } },
    .{ .t = 0.56, .e = .io, .p = stance },
} };

/// E 落霆 (hit 0.12): skyward thunder roar summon.
pub const e: Clip = .{ .hit = 0.12, .blend_out = 0.20, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.12, .e = .in, .p = .{ .spine = .{ 0.20, 0, 0 }, .chest = .{ 0.26, 0, 0 }, .head = .{ -0.34, 0, 0 }, .hand_r = .{ 0.18, 0.36, 0.34 }, .weapon = .{ 0.0, 0, -0.3 }, .hand_l = .{ 0.18, 0.36, -0.34 }, .shield = .{ 0.0, 0, 0.3 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.52, .e = .io, .p = stance },
} };

/// R 天倾 (hit 0.15): huge leap then cataclysmic two-claw ground slam.
pub const r: Clip = .{ .hit = 0.15, .blend_in = 0.03, .blend_out = 0.24, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.10, .e = .io, .p = .{ .hip = .{ 0, 0.28, 0 }, .spine = .{ 0.20, 0, 0 }, .chest = .{ 0.22, 0, 0 }, .hand_r = .{ 0.22, 0.44, 0.26 }, .weapon = .{ -0.2, 0, 0 }, .hand_l = .{ 0.22, 0.44, -0.26 }, .shield = .{ -0.2, 0, 0 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.15, .e = .in, .p = .{ .hip = .{ 0.12, -0.28, 0 }, .spine = .{ -0.36, 0, 0 }, .chest = .{ -0.34, 0, 0 }, .head = .{ 0.38, 0, 0 }, .hand_r = .{ 0.52, -0.44, 0.18 }, .weapon = .{ -2.6, 0, 0 }, .hand_l = .{ 0.52, -0.44, -0.18 }, .shield = .{ -2.6, 0, 0 }, .fx = .{ 1, 0, 0 } } },
    .{ .t = 0.72, .e = .io, .p = stance },
} };

pub const dash: rig.Pose = .{ .hip = .{ 0.12, -0.22, 0 }, .spine = .{ -0.38, 0, 0 }, .chest = .{ -0.32, 0, 0 }, .head = .{ 0.56, 0, 0 }, .hand_r = .{ 0.44, -0.36, 0.24 }, .weapon = .{ -1.6, 0, 0 }, .hand_l = .{ 0.44, -0.36, -0.24 }, .shield = .{ -1.6, 0, 0 } };
pub const fidget: Clip = .{ .hit = 0, .blend_in = 0.25, .blend_out = 0.4, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.45, .p = .{ .spine = .{ 0.10, 0, 0 }, .chest = .{ 0.14, 0, 0 }, .hand_r = .{ 0.28, -0.06, 0.34 }, .weapon = .{ -0.5, 0, 0 }, .hand_l = .{ 0.28, -0.06, -0.34 }, .shield = .{ -0.5, 0, 0 } } },
    .{ .t = 1.15, .p = stance },
} };
pub const death: Clip = .{ .hit = 0, .blend_in = 0.04, .blend_out = 0.01, .keys = &.{
    .{ .t = 0, .p = stance },
    .{ .t = 0.18, .e = .out, .p = .{ .spine = .{ 0.22, 0, -0.10 }, .chest = .{ 0.22, 0, -0.10 } } },
    .{ .t = 0.55, .e = .in, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
    .{ .t = 9, .p = .{ .hip = .{ 0.06, -0.50, 0 }, .spine = .{ -0.60, 0, 0 }, .chest = .{ -0.50, 0.1, 0 }, .head = .{ 0.60, 0.2, 0 } } },
} };

pub const casts = [4]*const Clip{ &q, &w, &e, &r };
pub const set: rig.Set = .{ .stance = stance, .attack_a = &attack_a, .attack_b = &attack_b, .casts = casts, .fidget = &fidget, .death = &death, .dash = dash, .lean = 0.20 };

comptime {
    const def = data.hero(.storm);
    for (casts, def.abilities) |cl, a| if (@abs(cl.hit - a.windup) > 0.001) @compileError("clip hit time differs from windup: " ++ a.name);
}
