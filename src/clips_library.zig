//! Shared procedural animation library: 15 combat/locomotion `rig.Set` archetypes,
//! 35 signature skill cast `rig.Clip`s, and 8 sustained channel hold `rig.Pose`s.
const rig = @import("rig.zig");
const Clip = rig.Clip;
const Pose = rig.Pose;

// Shared reusable death & fidget clips
const death_collapse: Clip = .{ .hit = 0.35, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.25, .e = .out, .p = .{ .hip = .{ -0.06, -0.18, 0 }, .spine = .{ 0.25, 0, 0 }, .chest = .{ 0.30, 0, 0 }, .head = .{ -0.25, 0, 0 }, .hand_r = .{ 0.10, -0.35, 0.25 }, .hand_l = .{ 0.08, -0.35, -0.25 } } },
    .{ .t = 0.65, .e = .in, .p = .{ .hip = .{ -0.15, -0.78, 0 }, .hip_r = .{ -1.35, 0, 0.15 }, .spine = .{ -0.15, 0, 0 }, .chest = .{ -0.10, 0, 0 }, .head = .{ 0.15, 0, 0.2 }, .hand_r = .{ -0.10, -0.40, 0.35 }, .hand_l = .{ -0.15, -0.40, -0.35 }, .weapon = .{ -1.2, 0, 0.4 } } },
} };

const fidget_idle: Clip = .{ .hit = 0.5, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.6, .e = .io, .p = .{ .chest = .{ -0.02, 0, 0.12 }, .head = .{ -0.05, 0.04, 0.14 }, .hand_r = .{ 0.26, -0.20, 0.16 } } },
    .{ .t = 1.2, .e = .io, .p = .{} },
} };

// ============================== 35 SIGNATURE CAST CLIPS ==============================

pub const slash_wind: Clip = .{ .hit = 0.26, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .chest = .{ 0.06, 0, -0.55 }, .head = .{ 0, 0, 0.45 }, .hand_r = .{ -0.10, -0.14, 0.36 }, .weapon = .{ 0.9, 0.2, -0.4 }, .hand_l = .{ 0.34, -0.20, -0.06 } } },
    .{ .t = 0.26, .e = .snap, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .spine = .{ -0.16, 0, 0.42 }, .chest = .{ -0.18, 0, 0.52 }, .head = .{ 0.12, 0, -0.45 }, .hand_r = .{ 0.44, -0.12, -0.22 }, .weapon = .{ -1.55, 0.2, 0.95 }, .hand_l = .{ 0.06, -0.32, -0.26 }, .fx = .{ 1.0, 0.2, 0 } } },
    .{ .t = 0.62, .e = .io, .p = .{} },
} };

pub const wind_slash: Clip = .{ .hit = 0.24, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ -0.05, -0.06, 0 }, .chest = .{ 0.08, 0, -0.65 }, .hand_r = .{ -0.12, -0.16, 0.38 }, .weapon = .{ 1.1, 0.4, -0.5 }, .hand_l = .{ 0.30, -0.18, 0.06 } } },
    .{ .t = 0.24, .e = .snap, .p = .{ .hip = .{ 0.10, -0.08, 0 }, .spine = .{ -0.20, 0, 0.45 }, .chest = .{ -0.22, 0, 0.58 }, .head = .{ 0.10, 0, -0.45 }, .hand_r = .{ 0.48, -0.08, -0.26 }, .weapon = .{ -1.62, 0.3, 1.15 }, .fx = .{ 1.2, 0.4, 0 } } },
    .{ .t = 0.58, .e = .io, .p = .{} },
} };

pub const katana_thrust: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ -0.08, -0.10, 0 }, .chest = .{ -0.10, 0, -0.42 }, .hand_r = .{ 0.02, -0.22, 0.24 }, .weapon = .{ -1.42, 0, 0 }, .foot_r = .{ -0.22, 0.08, 0.18 }, .foot_l = .{ 0.22, 0.08, -0.18 } } },
    .{ .t = 0.22, .e = .snap, .p = .{ .hip = .{ 0.14, -0.12, 0 }, .spine = .{ -0.24, 0, 0.25 }, .chest = .{ -0.22, 0, 0.30 }, .hand_r = .{ 0.54, -0.10, 0.02 }, .weapon = .{ -1.55, 0, 0 }, .hand_l = .{ -0.08, -0.28, -0.22 }, .foot_l = .{ 0.28, 0.08, -0.18 }, .foot_r = .{ -0.26, 0.08, 0.18 }, .fx = .{ 1.0, 0.3, 0 } } },
    .{ .t = 0.56, .e = .io, .p = .{} },
} };

pub const overhead_slam: Clip = .{ .hit = 0.32, .blend_out = 0.22, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.20, .e = .out, .p = .{ .hip = .{ -0.05, 0.04, 0 }, .spine = .{ 0.22, 0, 0 }, .chest = .{ 0.26, 0, -0.08 }, .head = .{ -0.20, 0, 0 }, .hand_r = .{ 0.14, 0.38, 0.08 }, .hand_l = .{ 0.22, 0.28, -0.10 }, .weapon = .{ 0.85, 0, 0 }, .fx = .{ 0.6, 0, 0 } } },
    .{ .t = 0.32, .e = .in, .p = .{ .hip = .{ 0.10, -0.16, 0 }, .spine = .{ -0.34, 0, 0.06 }, .chest = .{ -0.30, 0, 0.08 }, .head = .{ 0.28, 0, 0 }, .hand_r = .{ 0.48, -0.32, 0.04 }, .hand_l = .{ 0.34, -0.30, -0.14 }, .weapon = .{ -2.10, 0, 0 }, .foot_l = .{ 0.24, 0.10, -0.18 }, .foot_r = .{ -0.18, 0.10, 0.18 }, .fx = .{ 1.4, 0.5, 0 } } },
    .{ .t = 0.72, .e = .io, .p = .{} },
} };

pub const heavy_charge: Clip = .{ .hit = 0.38, .blend_out = 0.24, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.26, .e = .out, .p = .{ .hip = .{ -0.08, -0.10, 0 }, .spine = .{ 0.24, 0, -0.24 }, .chest = .{ 0.28, 0, -0.28 }, .hand_r = .{ -0.06, 0.32, 0.24 }, .hand_l = .{ 0.12, 0.24, 0.04 }, .weapon = .{ 1.35, 0.15, 0 }, .fx = .{ 0.8, 0.2, 0 } } },
    .{ .t = 0.38, .e = .snap, .p = .{ .hip = .{ 0.12, -0.18, 0 }, .spine = .{ -0.38, 0, 0.12 }, .chest = .{ -0.32, 0, 0.18 }, .hand_r = .{ 0.50, -0.34, 0.02 }, .weapon = .{ -2.20, 0, 0.1 }, .hand_l = .{ 0.28, -0.34, -0.18 }, .fx = .{ 1.6, 0.8, 0 } } },
    .{ .t = 0.80, .e = .io, .p = .{} },
} };

pub const blade_spin: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .linear, .p = .{ .hip_r = .{ 0, 0, 1.5 }, .chest = .{ -0.10, 0, 1.5 }, .hand_r = .{ 0.42, -0.14, 0.22 }, .weapon = .{ -1.55, 0.2, 0.4 }, .hand_l = .{ 0.32, -0.14, -0.24 } } },
    .{ .t = 0.28, .e = .linear, .p = .{ .hip_r = .{ 0, 0, 3.1 }, .chest = .{ -0.12, 0, 3.1 }, .hand_r = .{ 0.42, -0.14, 0.22 }, .weapon = .{ -1.55, 0.2, 0.4 }, .fx = .{ 1.1, 0.6, 0 } } },
    .{ .t = 0.44, .e = .linear, .p = .{ .hip_r = .{ 0, 0, 4.7 }, .chest = .{ -0.10, 0, 4.7 }, .hand_r = .{ 0.36, -0.16, 0.18 }, .weapon = .{ -1.55, 0.1, 0.2 } } },
    .{ .t = 0.64, .e = .io, .p = .{} },
} };

pub const flurry_stab: Clip = .{ .hit = 0.20, .blend_out = 0.16, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.10, .e = .snap, .p = .{ .chest = .{ -0.12, 0, 0.22 }, .hand_r = .{ 0.48, -0.12, 0.06 }, .weapon = .{ -1.50, 0, 0 }, .hand_l = .{ 0.14, -0.22, -0.18 } } },
    .{ .t = 0.20, .e = .snap, .p = .{ .chest = .{ -0.12, 0, -0.22 }, .hand_l = .{ 0.48, -0.10, -0.06 }, .shield = .{ -1.50, 0, 0 }, .hand_r = .{ 0.14, -0.22, 0.18 }, .fx = .{ 1.0, 0.3, 0 } } },
    .{ .t = 0.30, .e = .snap, .p = .{ .chest = .{ -0.14, 0, 0.18 }, .hand_r = .{ 0.50, -0.08, 0.04 }, .weapon = .{ -1.55, 0, 0 } } },
    .{ .t = 0.52, .e = .io, .p = .{} },
} };

pub const bow_draw: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{ .hand_l = .{ 0.44, -0.06, -0.04 }, .hand_r = .{ 0.18, -0.18, 0.16 }, .shield = .{ 0, 0, 0 } } },
    .{ .t = 0.14, .e = .out, .p = .{ .hip_r = .{ 0, 0, -0.35 }, .chest = .{ 0.04, 0, -0.45 }, .head = .{ 0, 0, 0.45 }, .hand_l = .{ 0.50, -0.02, -0.08 }, .shield = .{ 0, 0, 0 }, .hand_r = .{ 0.02, 0.02, 0.24 } } },
    .{ .t = 0.22, .e = .snap, .p = .{ .hip_r = .{ 0, 0, -0.32 }, .chest = .{ 0.06, 0, -0.40 }, .head = .{ -0.04, 0, 0.40 }, .hand_l = .{ 0.52, -0.01, -0.08 }, .hand_r = .{ -0.14, 0.04, 0.28 }, .fx = .{ 1.0, 0.2, 0 } } },
    .{ .t = 0.50, .e = .io, .p = .{} },
} };

pub const rifle_snipe: Clip = .{ .hit = 0.24, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{ .hand_r = .{ 0.30, -0.12, 0.10 }, .hand_l = .{ 0.46, -0.10, -0.04 }, .weapon = .{ -1.48, 0, 0 } } },
    .{ .t = 0.16, .e = .out, .p = .{ .hip = .{ -0.04, -0.06, 0 }, .chest = .{ -0.08, 0, -0.22 }, .head = .{ 0.08, 0, 0.22 }, .hand_r = .{ 0.26, -0.06, 0.10 }, .hand_l = .{ 0.48, -0.06, -0.02 }, .weapon = .{ -1.52, 0, 0 } } },
    .{ .t = 0.24, .e = .snap, .p = .{ .hip = .{ -0.08, -0.06, 0 }, .spine = .{ 0.12, 0, -0.22 }, .chest = .{ 0.14, 0, -0.20 }, .hand_r = .{ 0.20, 0.02, 0.10 }, .hand_l = .{ 0.42, 0.02, -0.02 }, .weapon = .{ -1.24, 0, 0 }, .fx = .{ 1.3, 0.5, 0 } } },
    .{ .t = 0.56, .e = .io, .p = .{} },
} };

pub const gun_barrage: Clip = .{ .hit = 0.20, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.10, .e = .snap, .p = .{ .chest = .{ -0.06, 0, 0.14 }, .hand_r = .{ 0.46, -0.08, 0.08 }, .weapon = .{ -1.50, 0, 0 }, .hand_l = .{ 0.42, -0.12, -0.12 }, .shield = .{ -1.50, 0, 0 } } },
    .{ .t = 0.22, .e = .snap, .p = .{ .chest = .{ -0.06, 0, -0.16 }, .hand_r = .{ 0.42, -0.12, 0.12 }, .weapon = .{ -1.35, 0, 0 }, .hand_l = .{ 0.48, -0.06, -0.06 }, .shield = .{ -1.35, 0, 0 }, .fx = .{ 1.2, 0.4, 0 } } },
    .{ .t = 0.48, .e = .io, .p = .{} },
} };

pub const backflip_shot: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ -0.06, 0.22, 0 }, .chest = .{ 0.24, 0, 0 }, .hand_r = .{ 0.46, -0.10, 0.10 }, .weapon = .{ -1.45, 0, 0 }, .hand_l = .{ 0.44, -0.12, -0.10 }, .shield = .{ -1.45, 0, 0 }, .foot_l = .{ 0.10, 0.28, -0.18 }, .foot_r = .{ -0.10, 0.28, 0.18 } } },
    .{ .t = 0.26, .e = .snap, .p = .{ .hip = .{ -0.10, 0.18, 0 }, .chest = .{ 0.18, 0, 0 }, .hand_r = .{ 0.42, -0.04, 0.12 }, .weapon = .{ -1.25, 0, 0 }, .fx = .{ 1.1, 0.3, 0 } } },
    .{ .t = 0.54, .e = .io, .p = .{} },
} };

pub const orb_throw: Clip = .{ .hit = 0.24, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .chest = .{ 0.10, 0, -0.36 }, .head = .{ -0.05, 0, 0.35 }, .hand_r = .{ -0.10, 0.06, 0.28 }, .hand_l = .{ 0.24, -0.18, -0.16 } } },
    .{ .t = 0.24, .e = .snap, .p = .{ .hip = .{ 0.06, -0.06, 0 }, .chest = .{ -0.16, 0, 0.36 }, .head = .{ 0.10, 0, -0.30 }, .hand_r = .{ 0.50, 0.02, -0.04 }, .weapon = .{ -1.35, 0, 0 }, .hand_l = .{ 0.04, -0.30, -0.22 }, .fx = .{ 1.2, 0.4, 0 } } },
    .{ .t = 0.54, .e = .io, .p = .{} },
} };

pub const kiss_charm: Clip = .{ .hit = 0.24, .blend_out = 0.22, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.12, .e = .out, .p = .{ .chest = .{ 0.08, 0, -0.16 }, .head = .{ -0.08, 0.10, 0.12 }, .hand_r = .{ 0.28, 0.12, 0.06 }, .hand_l = .{ 0.12, -0.24, -0.20 } } },
    .{ .t = 0.24, .e = .snap, .p = .{ .chest = .{ -0.10, 0, 0.22 }, .hand_r = .{ 0.50, 0.04, -0.02 }, .hand_l = .{ 0.06, -0.24, -0.24 }, .fx = .{ 1.1, 0.6, 0 } } },
    .{ .t = 0.58, .e = .io, .p = .{} },
} };

pub const card_flick: Clip = .{ .hit = 0.20, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.10, .e = .out, .p = .{ .chest = .{ 0.04, 0, -0.40 }, .hand_r = .{ 0.02, -0.06, 0.30 } } },
    .{ .t = 0.20, .e = .snap, .p = .{ .chest = .{ -0.08, 0, 0.32 }, .hand_r = .{ 0.48, -0.02, -0.14 }, .hand_l = .{ 0.22, -0.22, -0.14 }, .fx = .{ 1.0, 0.2, 0 } } },
    .{ .t = 0.48, .e = .io, .p = .{} },
} };

pub const staff_raise: Clip = .{ .hit = 0.24, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ -0.02, -0.04, 0 }, .chest = .{ 0.10, 0, 0.12 }, .hand_r = .{ 0.32, 0.24, 0.16 }, .weapon = .{ -0.2, 0, 0 } } },
    .{ .t = 0.24, .e = .snap, .p = .{ .spine = .{ 0.12, 0, 0 }, .chest = .{ 0.16, 0, -0.10 }, .hand_r = .{ 0.28, 0.38, 0.12 }, .weapon = .{ 0.05, 0, 0 }, .hand_l = .{ 0.34, 0.02, -0.14 }, .fx = .{ 1.3, 0.5, 0 } } },
    .{ .t = 0.60, .e = .io, .p = .{} },
} };

pub const staff_toss: Clip = .{ .hit = 0.24, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .chest = .{ 0.12, 0, -0.28 }, .hand_r = .{ -0.08, 0.16, 0.22 }, .weapon = .{ 0.6, 0, 0 } } },
    .{ .t = 0.24, .e = .snap, .p = .{ .chest = .{ -0.16, 0, 0.26 }, .hand_r = .{ 0.46, 0.06, -0.04 }, .weapon = .{ -1.45, 0, 0 }, .fx = .{ 1.2, 0.4, 0 } } },
    .{ .t = 0.56, .e = .io, .p = .{} },
} };

pub const sky_summon: Clip = .{ .hit = 0.26, .blend_out = 0.24, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.16, .e = .out, .p = .{ .spine = .{ 0.16, 0, 0 }, .chest = .{ 0.22, 0, 0 }, .head = .{ -0.28, 0, 0 }, .hand_r = .{ 0.22, 0.36, 0.16 }, .hand_l = .{ 0.22, 0.36, -0.16 }, .weapon = .{ 0.0, 0, 0 } } },
    .{ .t = 0.26, .e = .snap, .p = .{ .spine = .{ 0.18, 0, 0 }, .chest = .{ 0.24, 0, 0 }, .head = .{ -0.32, 0, 0 }, .hand_r = .{ 0.26, 0.42, 0.18 }, .hand_l = .{ 0.26, 0.42, -0.18 }, .fx = .{ 1.5, 0.8, 0 } } },
    .{ .t = 0.68, .e = .io, .p = .{} },
} };

pub const beam_channel: Clip = .{ .hit = 0.26, .blend_out = 0.22, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.16, .e = .out, .p = .{ .chest = .{ 0.12, 0, 0 }, .hand_r = .{ 0.24, 0.10, 0.20 }, .hand_l = .{ 0.24, 0.10, -0.20 } } },
    .{ .t = 0.26, .e = .snap, .p = .{ .hip = .{ -0.04, -0.08, 0 }, .spine = .{ -0.14, 0, 0 }, .chest = .{ -0.14, 0, 0 }, .hand_r = .{ 0.48, -0.04, 0.06 }, .hand_l = .{ 0.48, -0.04, -0.06 }, .weapon = .{ -1.52, 0, 0 }, .fx = .{ 1.6, 0.8, 0 } } },
    .{ .t = 0.72, .e = .io, .p = .{} },
} };

pub const heal_bless: Clip = .{ .hit = 0.22, .blend_out = 0.22, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .chest = .{ 0.08, 0, 0 }, .hand_r = .{ 0.26, 0.14, 0.08 }, .hand_l = .{ 0.26, 0.14, -0.08 }, .weapon = .{ 0.0, 0, 0 } } },
    .{ .t = 0.22, .e = .io, .p = .{ .chest = .{ -0.04, 0, 0 }, .hand_r = .{ 0.42, 0.20, 0.20 }, .hand_l = .{ 0.42, 0.20, -0.20 }, .fx = .{ 1.4, 0.6, 0 } } },
    .{ .t = 0.56, .e = .io, .p = .{} },
} };

pub const tether_drain: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.22, .e = .snap, .p = .{ .chest = .{ -0.10, 0, 0.18 }, .hand_r = .{ 0.46, -0.06, 0.10 }, .hand_l = .{ 0.36, -0.16, -0.12 }, .weapon = .{ -1.30, 0, 0 }, .fx = .{ 1.2, 0.5, 0 } } },
    .{ .t = 0.56, .e = .io, .p = .{} },
} };

pub const ground_stomp: Clip = .{ .hit = 0.26, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ 0, 0.12, 0 }, .foot_r = .{ 0.08, 0.32, 0.20 }, .hand_r = .{ 0.20, 0.06, 0.24 }, .hand_l = .{ 0.20, 0.06, -0.24 } } },
    .{ .t = 0.26, .e = .in, .p = .{ .hip = .{ 0.04, -0.18, 0 }, .spine = .{ -0.20, 0, 0 }, .chest = .{ -0.18, 0, 0 }, .foot_r = .{ 0.14, 0.08, 0.22 }, .hand_r = .{ 0.28, -0.34, 0.26 }, .hand_l = .{ 0.28, -0.34, -0.26 }, .fx = .{ 1.4, 0.6, 0 } } },
    .{ .t = 0.60, .e = .io, .p = .{} },
} };

pub const roar_buff: Clip = .{ .hit = 0.24, .blend_out = 0.22, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ 0, -0.10, 0 }, .chest = .{ -0.14, 0, 0 }, .hand_r = .{ 0.24, -0.26, -0.06 }, .hand_l = .{ 0.24, -0.26, 0.06 } } },
    .{ .t = 0.24, .e = .snap, .p = .{ .spine = .{ 0.24, 0, 0 }, .chest = .{ 0.28, 0, 0 }, .head = .{ -0.34, 0, 0 }, .hand_r = .{ 0.10, 0.08, 0.38 }, .hand_l = .{ 0.10, 0.08, -0.38 }, .fx = .{ 1.5, 0.8, 0 } } },
    .{ .t = 0.62, .e = .io, .p = .{} },
} };

pub const breath_roar: Clip = .{ .hit = 0.26, .blend_out = 0.22, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .spine = .{ 0.18, 0, 0 }, .head = .{ -0.26, 0, 0 }, .hand_r = .{ 0.06, -0.12, 0.30 }, .hand_l = .{ 0.06, -0.12, -0.30 } } },
    .{ .t = 0.26, .e = .snap, .p = .{ .spine = .{ -0.24, 0, 0 }, .chest = .{ -0.26, 0, 0 }, .head = .{ -0.06, 0, 0 }, .hand_r = .{ 0.14, -0.22, 0.36 }, .hand_l = .{ 0.14, -0.22, -0.36 }, .fx = .{ 1.6, 0.9, 0 } } },
    .{ .t = 0.64, .e = .io, .p = .{} },
} };

pub const leap_pounce: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ -0.06, -0.20, 0 }, .chest = .{ -0.22, 0, 0 }, .hand_r = .{ 0.10, -0.30, 0.22 }, .hand_l = .{ 0.10, -0.30, -0.22 } } },
    .{ .t = 0.22, .e = .snap, .p = .{ .hip = .{ 0.12, 0.22, 0 }, .chest = .{ -0.28, 0, 0 }, .hand_r = .{ 0.44, 0.12, 0.18 }, .hand_l = .{ 0.44, 0.12, -0.18 }, .foot_r = .{ -0.18, 0.24, 0.20 }, .foot_l = .{ -0.18, 0.24, -0.20 }, .fx = .{ 1.2, 0.5, 0 } } },
    .{ .t = 0.56, .e = .io, .p = .{} },
} };

pub const claw_rend: Clip = .{ .hit = 0.20, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.10, .e = .out, .p = .{ .chest = .{ 0.06, 0, -0.45 }, .hand_r = .{ 0.04, 0.12, 0.30 } } },
    .{ .t = 0.20, .e = .snap, .p = .{ .hip = .{ 0.08, -0.12, 0 }, .chest = .{ -0.24, 0, 0.46 }, .hand_r = .{ 0.46, -0.14, -0.18 }, .weapon = .{ -1.55, 0, 0.4 }, .hand_l = .{ 0.36, -0.22, -0.10 }, .fx = .{ 1.1, 0.4, 0 } } },
    .{ .t = 0.50, .e = .io, .p = .{} },
} };

pub const uppercut_punch: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ -0.06, -0.18, 0 }, .chest = .{ -0.12, 0, -0.42 }, .hand_r = .{ 0.04, -0.36, 0.22 } } },
    .{ .t = 0.22, .e = .snap, .p = .{ .hip = .{ 0.10, 0.06, 0 }, .spine = .{ 0.14, 0, 0.38 }, .chest = .{ 0.16, 0, 0.44 }, .hand_r = .{ 0.38, 0.36, -0.04 }, .weapon = .{ -0.35, 0, 0 }, .hand_l = .{ 0.06, -0.28, -0.22 }, .fx = .{ 1.3, 0.5, 0 } } },
    .{ .t = 0.54, .e = .io, .p = .{} },
} };

pub const roundhouse_kick: Clip = .{ .hit = 0.24, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.12, .e = .out, .p = .{ .hip_r = .{ 0, 0, -0.9 }, .chest = .{ 0.08, 0, 0.5 }, .foot_r = .{ 0.12, 0.42, 0.22 } } },
    .{ .t = 0.24, .e = .snap, .p = .{ .hip = .{ 0.04, 0.06, 0 }, .hip_r = .{ 0.25, -0.45, 0.45 }, .chest = .{ 0.16, 0.28, -0.4 }, .foot_r = .{ 0.52, 0.58, -0.06 }, .hand_r = .{ -0.12, 0.06, 0.26 }, .hand_l = .{ 0.18, -0.10, -0.28 }, .fx = .{ 1.3, 0.6, 0 } } },
    .{ .t = 0.56, .e = .io, .p = .{} },
} };

pub const sonic_wave: Clip = .{ .hit = 0.20, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.10, .e = .out, .p = .{ .chest = .{ 0.08, 0, -0.32 }, .hand_r = .{ 0.08, -0.12, 0.24 }, .hand_l = .{ 0.14, -0.16, -0.16 } } },
    .{ .t = 0.20, .e = .snap, .p = .{ .chest = .{ -0.14, 0, 0.24 }, .hand_r = .{ 0.52, -0.04, 0.04 }, .hand_l = .{ 0.46, -0.06, -0.04 }, .fx = .{ 1.1, 0.3, 0 } } },
    .{ .t = 0.50, .e = .io, .p = .{} },
} };

pub const hook_cast: Clip = .{ .hit = 0.24, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .chest = .{ 0.10, 0, -0.50 }, .hand_r = .{ -0.16, -0.14, 0.34 }, .weapon = .{ 0.9, 0.3, 0 } } },
    .{ .t = 0.24, .e = .snap, .p = .{ .hip = .{ 0.08, -0.08, 0 }, .chest = .{ -0.14, 0, 0.36 }, .hand_r = .{ 0.54, -0.06, -0.04 }, .weapon = .{ -1.55, 0, 0 }, .fx = .{ 1.2, 0.3, 0 } } },
    .{ .t = 0.58, .e = .io, .p = .{} },
} };

pub const shield_plant: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.12, .e = .out, .p = .{ .hip = .{ 0.04, -0.12, 0 }, .chest = .{ -0.12, 0, 0.18 }, .hand_l = .{ 0.46, -0.06, -0.04 }, .shield = .{ 0, 0, 0.35 } } },
    .{ .t = 0.22, .e = .snap, .p = .{ .hip = .{ 0.08, -0.16, 0 }, .chest = .{ -0.18, 0, 0.24 }, .hand_l = .{ 0.50, -0.16, 0.02 }, .shield = .{ -0.10, 0, 0.55 }, .hand_r = .{ 0.16, -0.22, 0.22 }, .fx = .{ 1.1, 0.6, 0 } } },
    .{ .t = 0.56, .e = .io, .p = .{} },
} };

pub const dash_blink: Clip = .{ .hit = 0.16, .blend_out = 0.16, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.16, .e = .snap, .p = .{ .hip = .{ 0.10, -0.10, 0 }, .spine = .{ -0.26, 0, 0 }, .chest = .{ -0.24, 0, 0.18 }, .hand_r = .{ -0.18, -0.24, 0.22 }, .hand_l = .{ -0.18, -0.24, -0.22 }, .weapon = .{ 0.85, 0, 0 }, .fx = .{ 1.2, 0.5, 0 } } },
    .{ .t = 0.40, .e = .io, .p = .{} },
} };

pub const toss_lob: Clip = .{ .hit = 0.24, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .chest = .{ 0.12, 0, -0.24 }, .hand_r = .{ -0.08, -0.24, 0.26 } } },
    .{ .t = 0.24, .e = .snap, .p = .{ .chest = .{ -0.12, 0, 0.24 }, .hand_r = .{ 0.36, 0.28, 0.06 }, .fx = .{ 1.1, 0.3, 0 } } },
    .{ .t = 0.52, .e = .io, .p = .{} },
} };

pub const whip_lash: Clip = .{ .hit = 0.22, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.12, .e = .out, .p = .{ .chest = .{ 0.08, 0, -0.45 }, .hand_r = .{ -0.08, 0.14, 0.32 }, .weapon = .{ 0.8, 0, 0 } } },
    .{ .t = 0.22, .e = .snap, .p = .{ .chest = .{ -0.18, 0, 0.42 }, .hand_r = .{ 0.52, -0.14, -0.14 }, .weapon = .{ -1.65, 0, 0.5 }, .fx = .{ 1.2, 0.4, 0 } } },
    .{ .t = 0.52, .e = .io, .p = .{} },
} };

pub const scissor_snip: Clip = .{ .hit = 0.20, .blend_out = 0.16, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.10, .e = .out, .p = .{ .chest = .{ 0.04, 0, -0.24 }, .hand_r = .{ 0.22, 0.06, 0.26 }, .hand_l = .{ 0.22, 0.06, -0.26 }, .weapon = .{ -1.30, 0, -0.35 } } },
    .{ .t = 0.20, .e = .snap, .p = .{ .hip = .{ 0.08, -0.06, 0 }, .chest = .{ -0.14, 0, 0.12 }, .hand_r = .{ 0.50, -0.06, 0.02 }, .hand_l = .{ 0.44, -0.08, -0.04 }, .weapon = .{ -1.55, 0, 0.15 }, .fx = .{ 1.2, 0.4, 0 } } },
    .{ .t = 0.48, .e = .io, .p = .{} },
} };

pub const dive_burrow: Clip = .{ .hit = 0.24, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .hip = .{ 0.08, 0.18, 0 }, .chest = .{ -0.38, 0, 0 }, .hand_r = .{ 0.32, 0.20, 0.16 }, .hand_l = .{ 0.32, 0.20, -0.16 } } },
    .{ .t = 0.24, .e = .in, .p = .{ .hip = .{ 0.14, -0.24, 0 }, .spine = .{ -0.45, 0, 0 }, .chest = .{ -0.36, 0, 0 }, .hand_r = .{ 0.38, -0.36, 0.18 }, .hand_l = .{ 0.38, -0.36, -0.18 }, .fx = .{ 1.3, 0.5, 0 } } },
    .{ .t = 0.58, .e = .io, .p = .{} },
} };

pub const self_flourish: Clip = .{ .hit = 0.22, .blend_out = 0.20, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .out, .p = .{ .chest = .{ 0.12, 0, 0.24 }, .hand_r = .{ 0.22, 0.20, 0.26 }, .hand_l = .{ 0.22, -0.16, -0.24 }, .weapon = .{ -0.2, 0, 0 } } },
    .{ .t = 0.28, .e = .io, .p = .{ .chest = .{ 0.16, 0, -0.22 }, .hand_r = .{ 0.30, 0.26, 0.20 }, .hand_l = .{ 0.30, 0.18, -0.20 }, .fx = .{ 1.4, 0.7, 0 } } },
    .{ .t = 0.56, .e = .io, .p = .{} },
} };

// ============================== 8 SUSTAINED CHANNEL POSES ==============================

pub const chan_beam: Pose = .{ .hip = .{ -0.04, -0.08, 0 }, .spine = .{ -0.12, 0, 0 }, .chest = .{ -0.12, 0, 0 }, .hand_r = .{ 0.46, -0.02, 0.08 }, .hand_l = .{ 0.46, -0.02, -0.08 }, .weapon = .{ -1.52, 0, 0 }, .fx = .{ 1.5, 0.7, 0 } };
pub const chan_whirl: Pose = .{ .hip = .{ 0, -0.08, 0 }, .chest = .{ -0.08, 0, 0.40 }, .hand_r = .{ 0.38, -0.10, 0.28 }, .hand_l = .{ 0.38, -0.10, -0.28 }, .weapon = .{ -1.55, 0, 0.2 }, .fx = .{ 1.4, 0.6, 0 } };
pub const chan_bow_draw: Pose = .{ .hip_r = .{ 0, 0, -0.35 }, .chest = .{ 0.04, 0, -0.45 }, .head = .{ 0, 0, 0.45 }, .hand_l = .{ 0.52, -0.02, -0.08 }, .hand_r = .{ 0.0, 0.02, 0.24 }, .fx = .{ 1.1, 0.4, 0 } };
pub const chan_overhead_charge: Pose = .{ .hip = .{ -0.06, -0.08, 0 }, .spine = .{ 0.20, 0, -0.14 }, .chest = .{ 0.24, 0, -0.16 }, .hand_r = .{ 0.12, 0.36, 0.14 }, .hand_l = .{ 0.18, 0.28, -0.10 }, .weapon = .{ 1.10, 0.1, 0 }, .fx = .{ 1.2, 0.5, 0 } };
pub const chan_shield_brace: Pose = .{ .hip = .{ -0.04, -0.14, 0 }, .chest = .{ -0.14, 0, 0.22 }, .hand_l = .{ 0.48, -0.08, -0.02 }, .shield = .{ 0, 0, 0.42 }, .hand_r = .{ 0.12, -0.22, 0.22 }, .fx = .{ 1.1, 0.5, 0 } };
pub const chan_gun_barrage: Pose = .{ .hip = .{ -0.04, -0.08, 0 }, .chest = .{ 0.04, 0, 0 }, .hand_r = .{ 0.44, -0.06, 0.12 }, .hand_l = .{ 0.44, -0.06, -0.12 }, .weapon = .{ -1.48, 0, 0 }, .shield = .{ -1.48, 0, 0 }, .fx = .{ 1.3, 0.5, 0 } };
pub const chan_sky_cast: Pose = .{ .hip = .{ 0, 0.04, 0 }, .spine = .{ 0.14, 0, 0 }, .chest = .{ 0.18, 0, 0 }, .head = .{ -0.24, 0, 0 }, .hand_r = .{ 0.24, 0.36, 0.18 }, .hand_l = .{ 0.24, 0.36, -0.18 }, .weapon = .{ 0, 0, 0 }, .fx = .{ 1.4, 0.7, 0 } };
pub const chan_tether: Pose = .{ .chest = .{ -0.10, 0, 0.18 }, .hand_r = .{ 0.48, -0.06, 0.08 }, .hand_l = .{ 0.34, -0.16, -0.14 }, .weapon = .{ -1.32, 0, 0 }, .fx = .{ 1.2, 0.5, 0 } };

// ============================== 15 LOCOMOTION / COMBAT SETS ==============================

const swing_a: Clip = .{ .hit = 0.26, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .io, .p = .{ .chest = .{ 0.04, 0, -0.38 }, .hand_r = .{ -0.06, -0.18, 0.26 }, .weapon = .{ 0.85, 0.2, 0 } } },
    .{ .t = 0.26, .e = .snap, .p = .{ .chest = .{ -0.14, 0, 0.38 }, .hand_r = .{ 0.44, -0.18, -0.14 }, .weapon = .{ -1.55, 0.2, 0.65 }, .hand_l = .{ 0.12, -0.32, -0.20 } } },
    .{ .t = 0.56, .e = .io, .p = .{} },
} };

const swing_b: Clip = .{ .hit = 0.26, .blend_out = 0.18, .keys = &.{
    .{ .t = 0.0, .p = .{} },
    .{ .t = 0.14, .e = .io, .p = .{ .chest = .{ 0.12, 0, 0.18 }, .hand_r = .{ 0.18, 0.24, 0.10 }, .weapon = .{ 0.65, 0, 0 } } },
    .{ .t = 0.26, .e = .snap, .p = .{ .chest = .{ -0.22, 0, -0.18 }, .hand_r = .{ 0.46, -0.26, 0.06 }, .weapon = .{ -1.85, 0, 0 } } },
    .{ .t = 0.58, .e = .io, .p = .{} },
} };

pub const set_sword_1h: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.05, 0 }, .chest = .{ -0.04, 0, -0.12 }, .hand_r = .{ 0.28, -0.22, 0.14 }, .hand_l = .{ 0.22, -0.34, -0.12 }, .weapon = .{ -0.45, 0.1, 0 } },
    .attack_a = &swing_a,
    .attack_b = &swing_b,
    .casts = .{ &slash_wind, &dash_blink, &slash_wind, &overhead_slam },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.08, -0.12, 0 }, .chest = .{ -0.24, 0, 0 }, .hand_r = .{ -0.14, -0.28, 0.24 }, .weapon = .{ 0.85, 0, 0 } },
    .lean = 0.06,
    .gait = .{ .stride_k = 1.0, .swing_r = 0.12, .swing_l = 0.18, .hand_r = .{ 0.18, -0.26, 0.20 }, .weapon = .{ 0.75, 0.15, -0.1 } },
};

pub const set_greatsword: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.08, 0 }, .chest = .{ -0.04, 0, -0.16 }, .hand_r = .{ 0.24, -0.18, 0.18 }, .hand_l = .{ 0.28, -0.26, -0.08 }, .weapon = .{ 0.48, 0.15, -0.20 } },
    .attack_a = &slash_wind,
    .attack_b = &overhead_slam,
    .casts = .{ &heavy_charge, &slash_wind, &dash_blink, &overhead_slam },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.10, -0.12, 0 }, .chest = .{ -0.26, 0, 0 }, .hand_r = .{ -0.18, -0.22, 0.24 }, .weapon = .{ 1.25, 0, 0 } },
    .lean = 0.08,
    .weapon_tip = .{ 0, 1.20, 0 },
    .gait = .{ .stride_k = 1.08, .width = 1.08, .swing_r = 0.06, .swing_l = 0.14, .hand_r = .{ 0.12, -0.22, 0.22 }, .weapon = .{ 1.05, 0.2, 0 } },
};

pub const set_katana: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.06, 0 }, .chest = .{ -0.06, 0, -0.22 }, .hand_r = .{ 0.22, -0.22, 0.16 }, .hand_l = .{ 0.16, -0.32, -0.14 }, .weapon = .{ -0.95, 0.15, 0.35 } },
    .attack_a = &katana_thrust,
    .attack_b = &wind_slash,
    .casts = .{ &wind_slash, &dash_blink, &katana_thrust, &blade_spin },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.10, -0.14, 0 }, .chest = .{ -0.28, 0, -0.18 }, .hand_r = .{ -0.18, -0.24, 0.24 }, .weapon = .{ 1.1, 0, 0 } },
    .lean = 0.10,
    .weapon_tip = .{ 0.06, 1.12, 0 },
    .gait = .{ .stride_k = 0.96, .bounce = 0.08, .hand_r = .{ 0.06, -0.28, 0.24 }, .weapon = .{ 1.15, 0.2, -0.2 } },
};

pub const set_assassin_dual: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.10, 0 }, .chest = .{ -0.14, 0, 0.10 }, .hand_r = .{ 0.24, -0.22, 0.18 }, .hand_l = .{ 0.24, -0.22, -0.18 }, .weapon = .{ -1.25, 0, 0 }, .shield = .{ -1.25, 0, 0 } },
    .attack_a = &flurry_stab,
    .attack_b = &claw_rend,
    .casts = .{ &flurry_stab, &dash_blink, &blade_spin, &claw_rend },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.10, -0.16, 0 }, .chest = .{ -0.30, 0, 0 }, .hand_r = .{ -0.22, -0.22, 0.22 }, .hand_l = .{ -0.22, -0.22, -0.22 }, .weapon = .{ 1.1, 0, 0 }, .shield = .{ 1.1, 0, 0 } },
    .lean = 0.14,
    .weapon_tip = .{ 0, 0.45, 0 },
    .offhand_tip = .{ 0, 0.45, 0 },
    .dual_trail = true,
    .gait = .{ .stride_k = 0.92, .stance = 0.48, .lift = 1.15, .hand_r = .{ 0.04, -0.26, 0.22 }, .hand_l = .{ 0.04, -0.26, -0.22 }, .weapon = .{ 1.0, 0, 0 }, .shield = .{ 1.0, 0, 0 } },
};

pub const set_polearm: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.05, 0 }, .chest = .{ -0.04, 0, -0.16 }, .hand_r = .{ 0.28, -0.16, 0.14 }, .hand_l = .{ 0.34, -0.24, -0.06 }, .weapon = .{ -0.85, 0.12, 0.18 } },
    .attack_a = &katana_thrust,
    .attack_b = &slash_wind,
    .casts = .{ &katana_thrust, &leap_pounce, &blade_spin, &overhead_slam },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.10, -0.10, 0 }, .chest = .{ -0.24, 0, 0 }, .hand_r = .{ 0.38, -0.18, 0.08 }, .weapon = .{ -1.48, 0, 0 } },
    .lean = 0.08,
    .weapon_tip = .{ 0, 1.48, 0 },
    .gait = .{ .stride_k = 1.04, .hand_r = .{ 0.20, -0.20, 0.18 }, .weapon = .{ -0.65, 0.1, 0 } },
};

pub const set_juggernaut: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.08, 0 }, .chest = .{ -0.04, 0, -0.06 }, .hand_r = .{ 0.24, -0.24, 0.22 }, .hand_l = .{ 0.20, -0.34, -0.22 }, .weapon = .{ 0.55, 0.2, 0 } },
    .attack_a = &swing_a,
    .attack_b = &overhead_slam,
    .casts = .{ &overhead_slam, &roar_buff, &ground_stomp, &heavy_charge },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.10, -0.12, 0 }, .chest = .{ -0.24, 0, 0 }, .hand_r = .{ 0.32, -0.20, 0.18 }, .weapon = .{ -0.95, 0, 0 } },
    .lean = 0.06,
    .weapon_tip = .{ 0, 1.05, 0 },
    .gait = .{ .asym = 0.06, .stride_k = 1.12, .width = 1.12, .drop = 1.15, .sway = 1.1, .hand_r = .{ 0.12, -0.26, 0.24 }, .weapon = .{ 0.85, 0.2, 0 } },
};

pub const set_vanguard_shield: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.06, 0 }, .chest = .{ -0.05, 0, 0.16 }, .hand_r = .{ 0.24, -0.24, 0.18 }, .hand_l = .{ 0.40, -0.12, -0.06 }, .weapon = .{ -0.35, 0, 0 }, .shield = .{ 0, 0, 0.35 } },
    .attack_a = &swing_a,
    .attack_b = &shield_plant,
    .casts = .{ &shield_plant, &roar_buff, &dash_blink, &overhead_slam },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.10, -0.12, 0 }, .chest = .{ -0.22, 0, 0.25 }, .hand_l = .{ 0.48, -0.06, 0 }, .shield = .{ 0, 0, 0.55 } },
    .lean = 0.05,
    .gait = .{ .stride_k = 1.06, .width = 1.08, .hand_l = .{ 0.38, -0.14, -0.06 }, .shield = .{ 0, 0, 0.35 }, .weapon = .{ 0.3, 0, 0 } },
};

pub const set_archer_bow: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.04, 0 }, .chest = .{ 0.02, 0, -0.22 }, .head = .{ 0, 0, 0.22 }, .hand_l = .{ 0.42, -0.06, -0.06 }, .hand_r = .{ 0.16, -0.22, 0.18 }, .shield = .{ 0, 0, 0 } },
    .attack_a = &bow_draw,
    .attack_b = &bow_draw,
    .casts = .{ &bow_draw, &backflip_shot, &sky_summon, &bow_draw },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.08, -0.10, 0 }, .chest = .{ -0.18, 0, -0.20 }, .hand_l = .{ 0.28, -0.16, -0.18 } },
    .lean = 0.04,
    .weapon_tip = .{ 0.16, 0.05, 0 },
    .offhand_tip = .{ 0.16, 0.05, 0 },
    .gait = .{ .stride_k = 0.94, .stance = 0.50, .lift = 1.1, .hand_l = .{ 0.32, -0.14, -0.12 }, .hand_r = .{ 0.14, -0.26, 0.18 } },
};

pub const set_gunner_rifle: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.05, 0 }, .chest = .{ -0.02, 0, -0.18 }, .head = .{ 0.02, 0, 0.18 }, .hand_r = .{ 0.28, -0.12, 0.10 }, .hand_l = .{ 0.44, -0.10, -0.04 }, .weapon = .{ -1.48, 0, 0 } },
    .attack_a = &rifle_snipe,
    .attack_b = &rifle_snipe,
    .casts = .{ &rifle_snipe, &backflip_shot, &toss_lob, &rifle_snipe },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.08, -0.10, 0 }, .chest = .{ -0.20, 0, 0 }, .hand_r = .{ 0.28, -0.16, 0.10 }, .weapon = .{ -1.05, 0, 0 } },
    .lean = 0.04,
    .weapon_tip = .{ 0, 1.0, 0 },
    .gait = .{ .stride_k = 0.95, .hand_r = .{ 0.26, -0.14, 0.12 }, .hand_l = .{ 0.42, -0.12, -0.04 }, .weapon = .{ -1.25, 0.1, 0 } },
};

pub const set_gunner_dual: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.04, 0 }, .chest = .{ -0.04, 0, 0 }, .hand_r = .{ 0.38, -0.10, 0.14 }, .hand_l = .{ 0.38, -0.10, -0.14 }, .weapon = .{ -1.45, 0, 0 }, .shield = .{ -1.45, 0, 0 } },
    .attack_a = &gun_barrage,
    .attack_b = &gun_barrage,
    .casts = .{ &gun_barrage, &backflip_shot, &toss_lob, &gun_barrage },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.08, -0.12, 0 }, .chest = .{ -0.22, 0, 0 }, .hand_r = .{ 0.20, -0.18, 0.20 }, .hand_l = .{ 0.20, -0.18, -0.20 }, .weapon = .{ -1.0, 0, 0 }, .shield = .{ -1.0, 0, 0 } },
    .lean = 0.07,
    .weapon_tip = .{ 0, 0.40, 0 },
    .offhand_tip = .{ 0, 0.40, 0 },
    .dual_trail = true,
    .gait = .{ .stride_k = 0.92, .bounce = 0.10, .hand_r = .{ 0.28, -0.14, 0.16 }, .hand_l = .{ 0.28, -0.14, -0.16 }, .weapon = .{ -1.15, 0, 0 }, .shield = .{ -1.15, 0, 0 } },
};

pub const set_mage_staff: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.04, 0 }, .chest = .{ 0.02, 0, 0 }, .hand_r = .{ 0.26, -0.18, 0.16 }, .hand_l = .{ 0.18, -0.28, -0.14 }, .weapon = .{ -0.25, 0.06, 0 } },
    .attack_a = &staff_toss,
    .attack_b = &orb_throw,
    .casts = .{ &staff_toss, &sky_summon, &staff_raise, &beam_channel },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.06, -0.06, 0 }, .chest = .{ -0.18, 0, 0 }, .hand_r = .{ 0.14, -0.22, 0.22 }, .weapon = .{ 0.45, 0, 0 } },
    .lean = 0.03,
    .weapon_tip = .{ 0, 1.24, 0 },
    .gait = .{ .stride_k = 0.96, .sway = 0.85, .hand_r = .{ 0.22, -0.18, 0.18 }, .weapon = .{ -0.15, 0.05, 0 } },
};

pub const set_mage_orb: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.04, 0 }, .chest = .{ 0.02, 0, -0.08 }, .hand_r = .{ 0.30, -0.12, 0.16 }, .hand_l = .{ 0.24, -0.22, -0.14 }, .weapon = .{ -0.60, 0, 0 } },
    .attack_a = &orb_throw,
    .attack_b = &card_flick,
    .casts = .{ &orb_throw, &kiss_charm, &heal_bless, &beam_channel },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.06, 0.08, 0 }, .chest = .{ -0.18, 0, 0 }, .hand_r = .{ -0.10, -0.18, 0.22 }, .hand_l = .{ -0.10, -0.18, -0.22 } },
    .lean = 0.04,
    .weapon_tip = .{ 0, 0.22, 0 },
    .gait = .{ .stride_k = 0.94, .sway = 0.9, .hand_r = .{ 0.24, -0.12, 0.18 } },
};

pub const set_floating_ethereal: rig.Set = .{
    .stance = .{ .hip = .{ 0, 0.12, 0 }, .chest = .{ 0.04, 0, 0 }, .hand_r = .{ 0.26, -0.10, 0.22 }, .hand_l = .{ 0.26, -0.10, -0.22 }, .foot_r = .{ -0.06, 0.20, 0.12 }, .foot_l = .{ 0.04, 0.24, -0.12 }, .toe = .{ -0.4, -0.4, 0 }, .fx = .{ 0.8, 0.4, 0 } },
    .attack_a = &orb_throw,
    .attack_b = &staff_toss,
    .casts = .{ &orb_throw, &sky_summon, &tether_drain, &beam_channel },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.06, 0.22, 0 }, .chest = .{ -0.24, 0, 0 }, .hand_r = .{ -0.18, -0.16, 0.26 }, .hand_l = .{ -0.18, -0.16, -0.26 }, .foot_r = .{ -0.14, 0.28, 0.12 }, .foot_l = .{ -0.14, 0.28, -0.12 } },
    .lean = 0.14,
    .gait = .{ .stride_k = 0.98, .lift = 0.45, .drop = 0.25, .bounce = 0.18, .hand_r = .{ 0.18, -0.14, 0.24 }, .hand_l = .{ 0.18, -0.14, -0.24 } },
};

pub const set_martial_monk: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.08, 0 }, .chest = .{ -0.06, 0, -0.16 }, .hand_r = .{ 0.34, -0.04, 0.10 }, .hand_l = .{ 0.42, -0.08, -0.08 } },
    .attack_a = &uppercut_punch,
    .attack_b = &roundhouse_kick,
    .casts = .{ &sonic_wave, &self_flourish, &dash_blink, &roundhouse_kick },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.10, -0.08, 0 }, .chest = .{ -0.26, 0, 0 }, .hand_r = .{ 0.44, -0.06, 0.06 }, .foot_r = .{ 0.36, 0.30, 0.12 } },
    .lean = 0.10,
    .kick_trail = true,
    .gait = .{ .stride_k = 0.95, .stance = 0.48, .lift = 1.15, .hand_r = .{ 0.28, -0.08, 0.14 }, .hand_l = .{ 0.32, -0.10, -0.14 } },
};

pub const set_beast_feral: rig.Set = .{
    .stance = .{ .hip = .{ -0.04, -0.14, 0 }, .spine = .{ -0.18, 0, 0 }, .chest = .{ -0.16, 0, 0 }, .head = .{ 0.16, 0, 0 }, .hand_r = .{ 0.24, -0.28, 0.24 }, .hand_l = .{ 0.24, -0.28, -0.24 }, .weapon = .{ -1.1, 0, 0 }, .shield = .{ -1.1, 0, 0 } },
    .attack_a = &claw_rend,
    .attack_b = &claw_rend,
    .casts = .{ &claw_rend, &roar_buff, &leap_pounce, &breath_roar },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.12, -0.14, 0 }, .spine = .{ -0.34, 0, 0 }, .chest = .{ -0.28, 0, 0 }, .hand_r = .{ 0.40, -0.14, 0.22 }, .hand_l = .{ 0.40, -0.14, -0.22 } },
    .lean = 0.20,
    .dual_trail = true,
    .gait = .{ .stride_k = 1.05, .stance = 0.46, .width = 1.15, .lift = 1.25, .torso_pitch = -0.24, .hand_r = .{ 0.18, -0.26, 0.26 }, .hand_l = .{ 0.18, -0.26, -0.26 } },
};

pub const set_yordle_bouncy: rig.Set = .{
    .stance = .{ .hip = .{ 0, -0.04, 0 }, .chest = .{ 0.02, 0, 0 }, .hand_r = .{ 0.24, -0.18, 0.18 }, .hand_l = .{ 0.24, -0.18, -0.18 }, .weapon = .{ -1.15, 0, 0 } },
    .attack_a = &toss_lob,
    .attack_b = &gun_barrage,
    .casts = .{ &toss_lob, &self_flourish, &backflip_shot, &sky_summon },
    .fidget = &fidget_idle,
    .death = &death_collapse,
    .dash = .{ .hip = .{ 0.08, 0.14, 0 }, .chest = .{ -0.16, 0, 0 }, .hand_r = .{ -0.14, 0.04, 0.24 }, .hand_l = .{ -0.14, 0.04, -0.24 } },
    .lean = 0.06,
    .gait = .{ .stride_k = 0.85, .stance = 0.48, .lift = 1.25, .bounce = 0.28, .sway = 1.15, .hand_r = .{ 0.20, -0.16, 0.20 }, .hand_l = .{ 0.20, -0.16, -0.20 }, .weapon = .{ -0.8, 0, 0 } },
};
