const std = @import("std");
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;
const v3 = mu.v3;

const o = mu.sOct;
const p = mu.sOpri;
const b = mu.sBox;
const s = mu.sSph;
const wb = mu.withBone;

pub const AccAsset = enum(u8) { acc_angel_wings, acc_beast_tail, acc_cape_royal, acc_cape_tattered, acc_clock_back, acc_demon_wings, acc_feather_cloak, acc_floating_blades, acc_floating_orbs, acc_fox_tails, acc_halo_ring, acc_ice_wings, acc_quiver_cloak, acc_scarf_flow, acc_serpent_tail, acc_spider_legs, acc_spiked_shell, acc_tech_pack, acc_tentacles, acc_third_arm };

fn slot(sl: u8, mul: f32, metal: f32, rough: f32, edge: f32, em: f32, team: f32) mu.PartStyle {
    return mu.modSlot(sl, mul, metal, rough, edge, em, team, false);
}

const b0: hs.GameBone = @fromBackingInt(@intCast(0));
const b1: hs.GameBone = @fromBackingInt(@intCast(1));
const b2: hs.GameBone = @fromBackingInt(@intCast(2));

fn buildWingPair(out: *BakeMesh, feather: mu.PartStyle, tip: mu.PartStyle, frame_st: mu.PartStyle, span: f32, feathered: bool) !void {
    try mu.addSphere(out, v3(-0.14, 0.04, 0), 0.052, 6, frame_st, b0);
    for ([2]struct { side: f32, bone: hs.GameBone }{ .{ .side = -1, .bone = b1 }, .{ .side = 1, .bone = b2 } }) |w| {
        const root = v3(-0.14, 0.06, w.side * 0.06);
        const elbow = v3(-0.22, 0.34, w.side * (0.34 * span));
        const wing_tip = v3(-0.28, 0.14, w.side * (0.72 * span));
        try mu.addOrientedPrism(out, root, elbow, v3(0, 1, 0), .{ 0.026, 0.020 }, .{ 0.020, 0.016 }, 4, frame_st, w.bone);
        try mu.addOrientedPrism(out, elbow, wing_tip, v3(0, 1, 0), .{ 0.020, 0.016 }, .{ 0.008, 0.008 }, 4, frame_st, w.bone);
        const feathers: usize = if (feathered) 5 else 3;
        for (0..feathers) |i| {
            const f = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(feathers - 1));
            const p0 = root.add(elbow.sub(root).mul(0.4 + 0.6 * f)).add(wing_tip.sub(elbow).mul(f * 0.55));
            try mu.addOrientedPrism(out, p0, p0.add(v3(-0.06, -0.32 - 0.14 * f, w.side * (0.14 + 0.22 * f) * span)), v3(1, 0, 0), .{ 0.014, 0.052 }, .{ 0.004, 0.012 }, 4, if (i % 2 == 0) feather else tip, w.bone);
        }
    }
}

fn buildCape(out: *BakeMesh, st_a: mu.PartStyle, st_b: mu.PartStyle, st_edge: mu.PartStyle, len: f32, width: f32, tattered: bool) !void {
    try mu.addTwoSidedRibbon(out, &.{
        .{ .p = v3(-0.13, 0.08, 0), .right = v3(0, 0, 1), .half_w = width * 0.55, .thick = 0.016, .st_front = st_a, .st_back = st_b, .st_edge = st_edge, .b0 = b0, .w0 = 0.65, .b1 = b1, .arch = 0.018 },
        .{ .p = v3(-0.22, -len * 0.45, 0), .right = v3(0, 0, 1), .half_w = width * (if (tattered) @as(f32, 0.85) else 1.05), .thick = 0.014, .st_front = st_a, .st_back = st_b, .st_edge = st_edge, .b0 = b1, .w0 = 0.65, .b1 = b2, .arch = 0.022 },
        .{ .p = v3(-0.32, -len, 0), .right = v3(0, 0, 1), .half_w = width * (if (tattered) @as(f32, 0.65) else 1.32), .thick = 0.010, .st_front = st_a, .st_back = st_b, .st_edge = st_edge, .b0 = b2, .arch = 0.016 },
    });
}

const acc_ops = std.enums.EnumArray(AccAsset, []const mu.ShapeOp).initDefault(&.{}, .{
    .acc_scarf_flow = &.{ wb(p(.{ 0, 0.04, 0 }, .{ 0, 0.10, 0 }, .{ 1, 0, 0 }, .{ 0.14, 0.14 }, .{ 0.14, 0.14 }, 8, 7), b0), wb(p(.{ -0.10, 0.06, -0.05 }, .{ -0.34, -0.34, -0.14 }, .{ 1, 0, 0 }, .{ 0.018, 0.062 }, .{ 0.012, 0.088 }, 4, 2), b1), wb(p(.{ -0.10, 0.06, 0.05 }, .{ -0.38, -0.48, 0.16 }, .{ 1, 0, 0 }, .{ 0.018, 0.056 }, .{ 0.010, 0.075 }, 4, 7), b2) },
    .acc_beast_tail = &.{ wb(p(.{ -0.12, 0.02, 0 }, .{ -0.36, -0.08, 0.06 }, .{ 0, 1, 0 }, .{ 0.048, 0.048 }, .{ 0.036, 0.036 }, 6, 0), b1), wb(p(.{ -0.36, -0.08, 0.06 }, .{ -0.66, 0.06, -0.06 }, .{ 0, 1, 0 }, .{ 0.036, 0.036 }, .{ 0.012, 0.012 }, 6, 1), b2) },
    .acc_serpent_tail = &.{ wb(p(.{ 0, 0.04, 0 }, .{ -0.24, -0.36, 0 }, .{ 1, 0, 0 }, .{ 0.15, 0.15 }, .{ 0.12, 0.12 }, 8, 2), b1), wb(p(.{ -0.24, -0.36, 0 }, .{ -0.72, -0.58, 0.14 }, .{ 0, 1, 0 }, .{ 0.12, 0.12 }, .{ 0.024, 0.024 }, 8, 7), b2) },
    .acc_clock_back = &.{ wb(p(.{ -0.23, 0.08, 0 }, .{ -0.17, 0.08, 0 }, .{ 1, 0, 0 }, .{ 0.28, 0.28 }, .{ 0.28, 0.28 }, 8, 6), b1), wb(p(.{ -0.24, 0.08, 0 }, .{ -0.16, 0.08, 0 }, .{ 1, 0, 0 }, .{ 0.18, 0.18 }, .{ 0.18, 0.18 }, 8, 7), b2) },
    .acc_third_arm = &.{ wb(p(.{ -0.12, 0.14, 0.12 }, .{ -0.08, 0.46, 0.24 }, .{ 1, 0, 0 }, .{ 0.036, 0.036 }, .{ 0.028, 0.028 }, 6, 6), b1), wb(p(.{ -0.08, 0.46, 0.24 }, .{ 0.18, 0.56, 0.22 }, .{ 0, 1, 0 }, .{ 0.028, 0.028 }, .{ 0.024, 0.024 }, 6, 6), b2), wb(s(.{ 0.18, 0.56, 0.22 }, 0.058, 6, 7), b2) },
});

fn buildAcc(out: *BakeMesh, kind: AccAsset, _: u8) !void {
    const styles = [_]mu.PartStyle{
        slot(2, 1.0, 0.0, 0.46, 0.54, 0.0, 0.0),  slot(3, 1.0, 0.0, 0.44, 0.56, 0.0, 0.0),  slot(4, 1.0, 0.0, 0.60, 0.52, 0.0, 0.35), slot(5, 1.0, 0.0, 0.64, 0.48, 0.0, 0.0),
        slot(6, 0.90, 0.0, 0.72, 0.42, 0.0, 0.0), slot(7, 1.0, 0.80, 0.30, 0.68, 0.0, 0.0), slot(8, 1.0, 0.88, 0.24, 0.76, 0.0, 0.0), slot(9, 1.0, 0.12, 0.28, 0.66, 0.48, 0.0),
    };
    const ops = acc_ops.get(kind);
    if (ops.len > 0) {
        try mu.emitShapes(out, ops, &styles, 6, null);
        return;
    }

    switch (kind) {
        .acc_angel_wings => try buildWingPair(out, styles[3], styles[6], styles[6], 1.05, true),
        .acc_demon_wings => try buildWingPair(out, styles[4], styles[7], styles[5], 1.0, false),
        .acc_ice_wings => try buildWingPair(out, styles[7], styles[3], styles[7], 0.95, true),
        .acc_feather_cloak => {
            try buildCape(out, styles[2], styles[3], styles[7], 0.88, 0.38, true);
            for ([2]struct { s: f32, b: hs.GameBone }{ .{ .s = -1, .b = b1 }, .{ .s = 1, .b = b2 } }) |w| try mu.addOrientedPrism(out, v3(-0.10, 0.06, w.s * 0.14), v3(-0.22, -0.30, w.s * 0.36), v3(1, 0, 0), .{ 0.032, 0.062 }, .{ 0.006, 0.012 }, 4, styles[7], w.b);
        },
        .acc_cape_royal => try buildCape(out, styles[2], styles[3], styles[6], 1.05, 0.42, false),
        .acc_cape_tattered => try buildCape(out, styles[2], styles[4], styles[7], 0.92, 0.34, true),
        .acc_quiver_cloak => {
            try buildCape(out, styles[2], styles[4], styles[6], 0.68, 0.28, false);
            try mu.addOctPrism(out, v3(-0.16, -0.18, 0.08), v3(-0.18, 0.24, -0.14), .{ 0.055, 0.055 }, .{ 0.065, 0.065 }, 6, styles[4], b0);
            for (0..3) |i| {
                const off = @as(f32, @floatFromInt(i)) * 0.025 - 0.025;
                try mu.addOctPrism(out, v3(-0.18 + off, 0.22, -0.14), v3(-0.18 + off, 0.36, -0.18), .{ 0.010, 0.010 }, .{ 0.004, 0.004 }, 4, styles[7], b0);
            }
        },
        .acc_fox_tails => {
            try mu.addSphere(out, v3(-0.12, 0, 0), 0.06, 6, styles[0], b0);
            for (0..5) |i| {
                const fi: f32 = @floatFromInt(i);
                const ang = (fi - 2.0) * 0.44;
                const bn = if (i < 2) b1 else if (i > 2) b2 else b0;
                const mid = v3(-0.42, 0.08 + @abs(fi - 2.0) * 0.06, @sin(ang) * 0.28);
                try mu.addOrientedPrism(out, v3(-0.14, 0.0, ang * 0.08), mid, v3(0, 1, 0), .{ 0.045, 0.045 }, .{ 0.088, 0.088 }, 6, styles[0], bn);
                try mu.addOrientedPrism(out, mid, v3(-0.68, 0.22 + @abs(fi - 2.0) * 0.08, @sin(ang) * 0.44), v3(0, 1, 0), .{ 0.088, 0.088 }, .{ 0.012, 0.012 }, 6, styles[1], bn);
            }
        },
        .acc_floating_blades => for (0..6) |i| {
            const a = @as(f32, @floatFromInt(i)) * std.math.tau / 6.0;
            const bn = if (i % 2 == 0) b1 else b2;
            const c = v3(-0.22 + @cos(a) * 0.12, 0.10 + @sin(a) * 0.24, @sin(a) * 0.36);
            try mu.addOctPrism(out, c.add(v3(0, -0.18, 0)), c.add(v3(0, 0.26, 0)), .{ 0.028, 0.008 }, .{ 0.004, 0.003 }, 4, styles[5], bn);
            try mu.addSphere(out, c, 0.024, 6, styles[7], bn);
        },
        .acc_floating_orbs => for (0..3) |i| {
            const a = @as(f32, @floatFromInt(i)) * std.math.tau / 3.0;
            try mu.addSphere(out, v3(-0.18 + @cos(a) * 0.28, 0.18 + @sin(a * 2.0) * 0.10, @sin(a) * 0.36), 0.082, 8, styles[7], if (i == 0) b1 else b2);
        },
        .acc_halo_ring => {
            const c = v3(-0.14, 0.26, 0);
            for (0..8) |i| {
                const a0 = @as(f32, @floatFromInt(i)) * std.math.tau / 8.0;
                const a1 = @as(f32, @floatFromInt(i + 1)) * std.math.tau / 8.0;
                try mu.addOrientedPrism(out, c.add(v3(0, @cos(a0) * 0.32, @sin(a0) * 0.32)), c.add(v3(0, @cos(a1) * 0.32, @sin(a1) * 0.32)), v3(1, 0, 0), .{ 0.024, 0.024 }, .{ 0.024, 0.024 }, 4, styles[if (i % 2 == 0) @as(usize, 6) else 7], b1);
            }
        },
        .acc_tech_pack => try mu.emitShapes(out, &.{
            wb(b(.{ -0.22, 0.02, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 0.12, 0.22, 0.18 }, 5), b0),
            wb(o(.{ -0.24, 0.16, -0.18 }, .{ -0.34, 0.36, -0.28 }, .{ 0.055, 0.055 }, .{ 0.068, 0.068 }, 6, 6), b1),
            wb(o(.{ -0.24, 0.16, 0.18 }, .{ -0.34, 0.36, 0.28 }, .{ 0.055, 0.055 }, .{ 0.068, 0.068 }, 6, 6), b2),
            wb(s(.{ -0.34, 0.36, -0.28 }, 0.048, 6, 7), b1),
            wb(s(.{ -0.34, 0.36, 0.28 }, 0.048, 6, 7), b2),
        }, &styles, 6, null),
        .acc_spiked_shell => {
            try mu.addSphere(out, v3(-0.16, 0.0, 0), 0.32, 8, styles[5], b0);
            for (0..6) |i| {
                const a = -0.8 + 0.32 * @as(f32, @floatFromInt(i));
                const root = v3(-0.38, @sin(a) * 0.24, @cos(a * 1.3) * 0.22);
                try mu.addOrientedPrism(out, root, root.add(v3(-0.24, @sin(a) * 0.12, @cos(a * 1.3) * 0.14)), v3(0, 1, 0), .{ 0.065, 0.065 }, .{ 0.008, 0.008 }, 4, styles[6], b1);
            }
        },
        .acc_spider_legs => {
            try mu.addSphere(out, v3(-0.16, 0.04, 0), 0.09, 6, styles[4], b0);
            for (0..4) |i| {
                const sz: f32 = if (i % 2 == 0) -1 else 1;
                const yy: f32 = if (i < 2) 0.12 else -0.02;
                const bn = if (sz < 0) b1 else b2;
                const p1 = v3(-0.32, yy + 0.34, sz * 0.38);
                try mu.addOrientedPrism(out, v3(-0.16, yy, sz * 0.06), p1, v3(0, 1, 0), .{ 0.026, 0.026 }, .{ 0.020, 0.020 }, 4, styles[5], bn);
                try mu.addOrientedPrism(out, p1, v3(-0.18, yy - 0.10, sz * 0.62), v3(0, 1, 0), .{ 0.020, 0.020 }, .{ 0.006, 0.006 }, 4, styles[7], bn);
            }
        },
        .acc_tentacles => for (0..4) |i| {
            const fi: f32 = @floatFromInt(i);
            const sz = (fi - 1.5) * 0.16;
            const bn = if (i < 2) b1 else b2;
            const p1 = v3(-0.38, 0.24 - @abs(sz) * 0.2, sz * 2.2);
            try mu.addOrientedPrism(out, v3(-0.12, 0.04 + (fi - 1.5) * 0.06, sz), p1, v3(0, 1, 0), .{ 0.042, 0.042 }, .{ 0.032, 0.032 }, 6, styles[2], bn);
            try mu.addOrientedPrism(out, p1, v3(-0.58, 0.42 - fi * 0.08, sz * 2.6), v3(0, 1, 0), .{ 0.032, 0.032 }, .{ 0.008, 0.008 }, 6, styles[7], bn);
        },
        else => unreachable,
    }
}

pub fn bakeAcc(gpa: std.mem.Allocator, kind: AccAsset) ![2]hs.BakedOutput {
    return mu.bakePair(gpa, kind, buildAcc);
}
