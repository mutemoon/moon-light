//! 20 bone-local dynamic silhouette accessories rigged with bones 0 (hub), 1 (L/mid), 2 (R/tip).
//! Mounted on `.chest` or `.hips` via `hero_look.drawAttachments`; uses GPU `pal_slot` 2..9.
const std = @import("std");
const math = @import("ui_kit").math;
const hs = @import("hero_spec.zig");
const mu = @import("mesh_util.zig");
const baker = @import("baker.zig");
const Vec3 = math.Vec3;
const BakeMesh = mu.BakeMesh;

pub const AccAsset = enum(u8) {
    acc_angel_wings,
    acc_beast_tail,
    acc_cape_royal,
    acc_cape_tattered,
    acc_clock_back,
    acc_demon_wings,
    acc_feather_cloak,
    acc_floating_blades,
    acc_floating_orbs,
    acc_fox_tails,
    acc_halo_ring,
    acc_ice_wings,
    acc_quiver_cloak,
    acc_scarf_flow,
    acc_serpent_tail,
    acc_spider_legs,
    acc_spiked_shell,
    acc_tech_pack,
    acc_tentacles,
    acc_third_arm,
};

fn shade(k: f32) [3]f32 {
    const lin = std.math.pow(f32, k, 2.2);
    return .{ lin, lin, lin };
}

fn slot(s: u8, mul: f32, metal: f32, rough: f32, edge: f32, em: f32, team: f32) mu.PartStyle {
    return .{
        .col = shade(mul),
        .emissive = em,
        .metal = metal,
        .rough = rough,
        .ao = 0.94,
        .edge = edge,
        .mat_id = if (em > 0.05) hs.MatId.anime_glow else if (team > 0.4) hs.MatId.anime_cloth_team else if (metal > 0.4) hs.MatId.anime_metal else hs.MatId.anime_cloth,
        .fam_id = if (em > 0.05) hs.Fam.glow else if (metal > 0.4) hs.Fam.anime_metal else hs.Fam.anime_cloth,
        .team_frac = team,
        .pal_slot = s,
    };
}

const b0: hs.GameBone = @enumFromInt(0);
const b1: hs.GameBone = @enumFromInt(1);
const b2: hs.GameBone = @enumFromInt(2);

fn buildWingPair(out: *BakeMesh, feather: mu.PartStyle, tip: mu.PartStyle, frame_st: mu.PartStyle, span: f32, feathered: bool) !void {
    try mu.addSphere(out, Vec3.init(-0.14, 0.04, 0), 0.052, 6, frame_st, b0);
    for ([2]struct { side: f32, bone: hs.GameBone }{ .{ .side = -1, .bone = b1 }, .{ .side = 1, .bone = b2 } }) |w| {
        const root = Vec3.init(-0.14, 0.06, w.side * 0.06);
        const elbow = Vec3.init(-0.22, 0.34, w.side * (0.34 * span));
        const wing_tip = Vec3.init(-0.28, 0.14, w.side * (0.72 * span));
        try mu.addOrientedPrism(out, root, elbow, Vec3.init(0, 1, 0), .{ 0.026, 0.020 }, .{ 0.020, 0.016 }, 4, frame_st, w.bone);
        try mu.addOrientedPrism(out, elbow, wing_tip, Vec3.init(0, 1, 0), .{ 0.020, 0.016 }, .{ 0.008, 0.008 }, 4, frame_st, w.bone);
        const feathers: usize = if (feathered) 5 else 3;
        for (0..feathers) |i| {
            const f = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(feathers - 1));
            const p0 = root.add(elbow.sub(root).mul(0.4 + 0.6 * f)).add(wing_tip.sub(elbow).mul(f * 0.55));
            const p1 = p0.add(Vec3.init(-0.06, -0.32 - 0.14 * f, w.side * (0.14 + 0.22 * f) * span));
            try mu.addOrientedPrism(out, p0, p1, Vec3.init(1, 0, 0), .{ 0.014, 0.052 }, .{ 0.004, 0.012 }, 4, if (i % 2 == 0) feather else tip, w.bone);
        }
    }
}

fn buildCape(out: *BakeMesh, st_a: mu.PartStyle, st_b: mu.PartStyle, st_edge: mu.PartStyle, len: f32, width: f32, tattered: bool) !void {
    const t0 = Vec3.init(-0.13, 0.08, 0);
    const t1 = Vec3.init(-0.22, -len * 0.45, 0);
    const t2 = Vec3.init(-0.32, -len, 0);
    try mu.addTwoSidedRibbon(out, &.{
        .{ .p = t0, .right = Vec3.init(0, 0, 1), .half_w = width * 0.55, .thick = 0.016, .st_front = st_a, .st_back = st_b, .st_edge = st_edge, .b0 = b0, .w0 = 0.65, .b1 = b1, .arch = 0.018 },
        .{ .p = t1, .right = Vec3.init(0, 0, 1), .half_w = width * (if (tattered) @as(f32, 0.85) else 1.05), .thick = 0.014, .st_front = st_a, .st_back = st_b, .st_edge = st_edge, .b0 = b1, .w0 = 0.65, .b1 = b2, .arch = 0.022 },
        .{ .p = t2, .right = Vec3.init(0, 0, 1), .half_w = width * (if (tattered) @as(f32, 0.65) else 1.32), .thick = 0.010, .st_front = st_a, .st_back = st_b, .st_edge = st_edge, .b0 = b2, .arch = 0.016 },
    });
}

fn buildAcc(out: *BakeMesh, kind: AccAsset) !void {
    const hair0 = slot(2, 1.0, 0.0, 0.46, 0.54, 0.0, 0.0);
    const hair1 = slot(3, 1.0, 0.0, 0.44, 0.56, 0.0, 0.0);
    const pri = slot(4, 1.0, 0.0, 0.60, 0.52, 0.0, 0.35);
    const sec = slot(5, 1.0, 0.0, 0.64, 0.48, 0.0, 0.0);
    const drk = slot(6, 0.90, 0.0, 0.72, 0.42, 0.0, 0.0);
    const met = slot(7, 1.0, 0.80, 0.30, 0.68, 0.0, 0.0);
    const trm = slot(8, 1.0, 0.88, 0.24, 0.76, 0.0, 0.0);
    const acc = slot(9, 1.0, 0.12, 0.28, 0.66, 0.48, 0.0);

    switch (kind) {
        .acc_angel_wings => try buildWingPair(out, sec, trm, trm, 1.05, true),
        .acc_demon_wings => try buildWingPair(out, drk, acc, met, 1.0, false),
        .acc_ice_wings => try buildWingPair(out, acc, sec, acc, 0.95, true),
        .acc_feather_cloak => {
            try buildCape(out, pri, sec, acc, 0.88, 0.38, true);
            for ([2]struct { s: f32, b: hs.GameBone }{ .{ .s = -1, .b = b1 }, .{ .s = 1, .b = b2 } }) |w| {
                try mu.addOrientedPrism(out, Vec3.init(-0.10, 0.06, w.s * 0.14), Vec3.init(-0.22, -0.30, w.s * 0.36), Vec3.init(1, 0, 0), .{ 0.032, 0.062 }, .{ 0.006, 0.012 }, 4, acc, w.b);
            }
        },
        .acc_cape_royal => try buildCape(out, pri, sec, trm, 1.05, 0.42, false),
        .acc_cape_tattered => try buildCape(out, pri, drk, acc, 0.92, 0.34, true),
        .acc_scarf_flow => {
            try mu.addCylinderLimb(out, Vec3.init(0, 0.04, 0), Vec3.init(0, 0.10, 0), .{ 0.14, 0.14 }, .{ 0.14, 0.14 }, 8, acc, b0);
            try mu.addOrientedPrism(out, Vec3.init(-0.10, 0.06, -0.05), Vec3.init(-0.34, -0.34, -0.14), Vec3.init(1, 0, 0), .{ 0.018, 0.062 }, .{ 0.012, 0.088 }, 4, pri, b1);
            try mu.addOrientedPrism(out, Vec3.init(-0.10, 0.06, 0.05), Vec3.init(-0.38, -0.48, 0.16), Vec3.init(1, 0, 0), .{ 0.018, 0.056 }, .{ 0.010, 0.075 }, 4, acc, b2);
        },
        .acc_quiver_cloak => {
            try buildCape(out, pri, drk, trm, 0.68, 0.28, false);
            try mu.addOctPrism(out, Vec3.init(-0.16, -0.18, 0.08), Vec3.init(-0.18, 0.24, -0.14), .{ 0.055, 0.055 }, .{ 0.065, 0.065 }, 6, drk, b0);
            for (0..3) |i| {
                const off = @as(f32, @floatFromInt(i)) * 0.025 - 0.025;
                try mu.addOctPrism(out, Vec3.init(-0.18 + off, 0.22, -0.14), Vec3.init(-0.18 + off, 0.36, -0.18), .{ 0.010, 0.010 }, .{ 0.004, 0.004 }, 4, acc, b0);
            }
        },
        .acc_fox_tails => {
            try mu.addSphere(out, Vec3.init(-0.12, 0, 0), 0.06, 6, hair0, b0);
            for (0..5) |i| {
                const fi: f32 = @floatFromInt(i);
                const ang = (fi - 2.0) * 0.44;
                const bone = if (i < 2) b1 else if (i > 2) b2 else b0;
                const root = Vec3.init(-0.14, 0.0, ang * 0.08);
                const mid = Vec3.init(-0.42, 0.08 + @abs(fi - 2.0) * 0.06, @sin(ang) * 0.28);
                const tip = Vec3.init(-0.68, 0.22 + @abs(fi - 2.0) * 0.08, @sin(ang) * 0.44);
                try mu.addOrientedPrism(out, root, mid, Vec3.init(0, 1, 0), .{ 0.045, 0.045 }, .{ 0.088, 0.088 }, 6, hair0, bone);
                try mu.addOrientedPrism(out, mid, tip, Vec3.init(0, 1, 0), .{ 0.088, 0.088 }, .{ 0.012, 0.012 }, 6, hair1, bone);
            }
        },
        .acc_beast_tail => {
            const p0 = Vec3.init(-0.12, 0.02, 0);
            const p1 = Vec3.init(-0.36, -0.08, 0.06);
            const p2 = Vec3.init(-0.66, 0.06, -0.06);
            try mu.addOrientedPrism(out, p0, p1, Vec3.init(0, 1, 0), .{ 0.048, 0.048 }, .{ 0.036, 0.036 }, 6, hair0, b1);
            try mu.addOrientedPrism(out, p1, p2, Vec3.init(0, 1, 0), .{ 0.036, 0.036 }, .{ 0.012, 0.012 }, 6, hair1, b2);
        },
        .acc_serpent_tail => {
            const p0 = Vec3.init(0, 0.04, 0);
            const p1 = Vec3.init(-0.24, -0.36, 0);
            const p2 = Vec3.init(-0.72, -0.58, 0.14);
            try mu.addOrientedPrism(out, p0, p1, Vec3.init(1, 0, 0), .{ 0.15, 0.15 }, .{ 0.12, 0.12 }, 8, pri, b1);
            try mu.addOrientedPrism(out, p1, p2, Vec3.init(0, 1, 0), .{ 0.12, 0.12 }, .{ 0.024, 0.024 }, 8, acc, b2);
        },
        .acc_floating_blades => {
            for (0..6) |i| {
                const a = @as(f32, @floatFromInt(i)) * std.math.tau / 6.0;
                const bone = if (i % 2 == 0) b1 else b2;
                const c = Vec3.init(-0.22 + @cos(a) * 0.12, 0.10 + @sin(a) * 0.24, @sin(a) * 0.36);
                try mu.addOctPrism(out, c.add(Vec3.init(0, -0.18, 0)), c.add(Vec3.init(0, 0.26, 0)), .{ 0.028, 0.008 }, .{ 0.004, 0.003 }, 4, met, bone);
                try mu.addSphere(out, c, 0.024, 6, acc, bone);
            }
        },
        .acc_floating_orbs => {
            for (0..3) |i| {
                const a = @as(f32, @floatFromInt(i)) * std.math.tau / 3.0;
                const c = Vec3.init(-0.18 + @cos(a) * 0.28, 0.18 + @sin(a * 2.0) * 0.10, @sin(a) * 0.36);
                try mu.addSphere(out, c, 0.082, 8, acc, if (i == 0) b1 else b2);
            }
        },
        .acc_halo_ring => {
            const c = Vec3.init(-0.14, 0.26, 0);
            const r: f32 = 0.32;
            for (0..8) |i| {
                const a0 = @as(f32, @floatFromInt(i)) * std.math.tau / 8.0;
                const a1 = @as(f32, @floatFromInt(i + 1)) * std.math.tau / 8.0;
                const p0 = c.add(Vec3.init(0, @cos(a0) * r, @sin(a0) * r));
                const p1 = c.add(Vec3.init(0, @cos(a1) * r, @sin(a1) * r));
                try mu.addOrientedPrism(out, p0, p1, Vec3.init(1, 0, 0), .{ 0.024, 0.024 }, .{ 0.024, 0.024 }, 4, if (i % 2 == 0) trm else acc, b1);
            }
        },
        .acc_clock_back => {
            const c = Vec3.init(-0.20, 0.08, 0);
            try mu.addCylinderLimb(out, c.add(Vec3.init(-0.03, 0, 0)), c.add(Vec3.init(0.03, 0, 0)), .{ 0.28, 0.28 }, .{ 0.28, 0.28 }, 8, trm, b1);
            try mu.addCylinderLimb(out, c.add(Vec3.init(-0.04, 0, 0)), c.add(Vec3.init(0.04, 0, 0)), .{ 0.18, 0.18 }, .{ 0.18, 0.18 }, 8, acc, b2);
        },
        .acc_tech_pack => {
            try mu.addBox(out, Vec3.init(-0.22, 0.02, 0), Vec3.init(1, 0, 0), Vec3.init(0, 1, 0), .{ 0.12, 0.22, 0.18 }, met, b0);
            for ([2]struct { s: f32, b: hs.GameBone }{ .{ .s = -1, .b = b1 }, .{ .s = 1, .b = b2 } }) |w| {
                try mu.addOctPrism(out, Vec3.init(-0.24, 0.16, w.s * 0.18), Vec3.init(-0.34, 0.36, w.s * 0.28), .{ 0.055, 0.055 }, .{ 0.068, 0.068 }, 6, trm, w.b);
                try mu.addSphere(out, Vec3.init(-0.34, 0.36, w.s * 0.28), 0.048, 6, acc, w.b);
            }
        },
        .acc_spiked_shell => {
            try mu.addSphere(out, Vec3.init(-0.16, 0.0, 0), 0.32, 8, met, b0);
            for (0..6) |i| {
                const a = -0.8 + 0.32 * @as(f32, @floatFromInt(i));
                const root = Vec3.init(-0.38, @sin(a) * 0.24, @cos(a * 1.3) * 0.22);
                const tip = root.add(Vec3.init(-0.24, @sin(a) * 0.12, @cos(a * 1.3) * 0.14));
                try mu.addOrientedPrism(out, root, tip, Vec3.init(0, 1, 0), .{ 0.065, 0.065 }, .{ 0.008, 0.008 }, 4, trm, b1);
            }
        },
        .acc_spider_legs => {
            try mu.addSphere(out, Vec3.init(-0.16, 0.04, 0), 0.09, 6, drk, b0);
            for (0..4) |i| {
                const sz: f32 = if (i % 2 == 0) -1 else 1;
                const yy: f32 = if (i < 2) 0.12 else -0.02;
                const bone = if (sz < 0) b1 else b2;
                const p0 = Vec3.init(-0.16, yy, sz * 0.06);
                const p1 = Vec3.init(-0.32, yy + 0.34, sz * 0.38);
                const p2 = Vec3.init(-0.18, yy - 0.10, sz * 0.62);
                try mu.addOrientedPrism(out, p0, p1, Vec3.init(0, 1, 0), .{ 0.026, 0.026 }, .{ 0.020, 0.020 }, 4, met, bone);
                try mu.addOrientedPrism(out, p1, p2, Vec3.init(0, 1, 0), .{ 0.020, 0.020 }, .{ 0.006, 0.006 }, 4, acc, bone);
            }
        },
        .acc_tentacles => {
            for (0..4) |i| {
                const fi: f32 = @floatFromInt(i);
                const sz = (fi - 1.5) * 0.16;
                const bone = if (i < 2) b1 else b2;
                const p0 = Vec3.init(-0.12, 0.04 + (fi - 1.5) * 0.06, sz);
                const p1 = Vec3.init(-0.38, 0.24 - @abs(sz) * 0.2, sz * 2.2);
                const p2 = Vec3.init(-0.58, 0.42 - fi * 0.08, sz * 2.6);
                try mu.addOrientedPrism(out, p0, p1, Vec3.init(0, 1, 0), .{ 0.042, 0.042 }, .{ 0.032, 0.032 }, 6, pri, bone);
                try mu.addOrientedPrism(out, p1, p2, Vec3.init(0, 1, 0), .{ 0.032, 0.032 }, .{ 0.008, 0.008 }, 6, acc, bone);
            }
        },
        .acc_third_arm => {
            const p0 = Vec3.init(-0.12, 0.14, 0.12);
            const p1 = Vec3.init(-0.08, 0.46, 0.24);
            const p2 = Vec3.init(0.18, 0.56, 0.22);
            try mu.addOrientedPrism(out, p0, p1, Vec3.init(1, 0, 0), .{ 0.036, 0.036 }, .{ 0.028, 0.028 }, 6, trm, b1);
            try mu.addOrientedPrism(out, p1, p2, Vec3.init(0, 1, 0), .{ 0.028, 0.028 }, .{ 0.024, 0.024 }, 6, trm, b2);
            try mu.addSphere(out, p2, 0.058, 6, acc, b2);
        },
    }
}

pub fn bakeAcc(gpa: std.mem.Allocator, kind: AccAsset) ![2]baker.BakedOutput {
    var pair: [2]baker.BakedOutput = undefined;
    for (0..2) |li| {
        var out = BakeMesh.init(gpa);
        errdefer out.deinit();
        try buildAcc(&out, kind);
        pair[li] = .{
            .verts = try out.verts.toOwnedSlice(gpa),
            .indices = try out.indices.toOwnedSlice(gpa),
        };
    }
    return pair;
}
