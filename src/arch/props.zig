const std = @import("std");
const assets = @import("../assets.zig");
const mesh_mod = @import("mesh.zig");
const ops = @import("ops.zig");
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;
const Vec3 = mesh_mod.Vec3;
const Band = mesh_mod.Band;

pub fn hasCadAsset(a: assets.Asset) bool {
    return a == .tower or a == .barracks or a == .core;
}

pub fn build(gpa: std.mem.Allocator, a: assets.Asset, lod: usize) !CadMesh {
    var m = CadMesh.init(gpa);
    errdefer m.deinit();
    switch (a) {
        .tower => try buildTower(&m, lod),
        .barracks => try buildBarracks(&m, lod),
        .core => try buildCore(&m, lod),
        else => unreachable,
    }
    return m;
}

fn buildTower(m: *CadMesh, lod: usize) !void {
    const bev: f32 = if (lod == 0) 0.018 else 0.0;
    const conc_side: Surf = .{ .mat = .blade, .band = .concrete_panel, .u_scale = 1.24, .ao = 0.96 };
    const conc_top: Surf = .{ .mat = .blade, .band = .concrete_curb, .u_scale = 1.24, .ao = 1.00 };
    const cap_surf: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 1.10, .ao = 0.95 };
    const lug_surf: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.72, .ao = 0.92, .edge = 0.64 };
    const neck_surf: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 0.90, .ao = 0.58 };

    const v0 = m.verts.items.len;
    try m.addBoxBeveled(Vec3.init(0, 0.105, 0), Vec3.init(0.68, 0.105, 0.68), bev, conc_side, conc_top);
    m.applyGroundAO(v0, 0.0, 0.22, 0.70);
    try m.addBoxBeveled(Vec3.init(0, 0.288, 0), Vec3.init(0.58, 0.078, 0.58), bev * 0.85, cap_surf, conc_top);
    try m.addBoxBeveled(Vec3.init(0, 0.377, 0), Vec3.init(0.518, 0.012, 0.518), bev * 0.35, cap_surf, cap_surf);

    for ([_]f32{ -1, 1 }) |sx| for ([_]f32{ -1, 1 }) |sz| {
        const vl = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(sx * 0.605, 0.195, sz * 0.605), Vec3.init(0.080, 0.108, 0.080), bev * 0.45, lug_surf, lug_surf);
        m.applyGroundAO(vl, 0.08, 0.16, 0.74);
        if (lod == 0) {
            try m.addBoxBeveled(Vec3.init(sx * 0.568, 0.318, sz * 0.568), Vec3.init(0.048, 0.022, 0.048), 0.004, lug_surf, lug_surf);
        }
    };
    try m.addBoxBeveled(Vec3.init(0, 0.414, 0), Vec3.init(0.446, 0.028, 0.446), bev * 0.35, neck_surf, neck_surf);

    const w: f32 = 0.48;
    const flute_side: Surf = .{ .mat = .bough, .band = .fluted_steel, .u_scale = 1.147, .ao = 0.98 };
    const flute_top: Surf = .{ .mat = .bough, .band = .tech_panel, .u_scale = 0.96, .ao = 0.88 };
    const v_shaft = m.verts.items.len;
    try m.addBoxBeveled(Vec3.init(0, 1.875, 0), Vec3.init(w, 1.445, w), if (lod == 0) 0.014 else 0.0, flute_side, flute_top);
    m.applyGroundAO(v_shaft, 0.43, 0.36, 0.78);

    const h: f32 = 0.405;
    const yc: f32 = 3.73;
    const y0 = yc - h;
    const y1 = yc + h;
    const frame_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.85, .ao = 0.96, .edge = 0.66 };
    const post_r: f32 = 0.0155;
    const rail_r: f32 = 0.013;
    const mid_r: f32 = 0.009;
    const b_sm: f32 = if (lod == 0) 0.003 else 0.0;

    for ([_]f32{ -1, 1 }) |sx| for ([_]f32{ -1, 1 }) |sz| {
        try m.addBoxBeveled(Vec3.init(sx * w, yc, sz * w), Vec3.init(post_r, h + rail_r, post_r), b_sm, frame_s, frame_s);
        if (lod == 0) {
            try m.addBoxBeveled(Vec3.init(sx * w, y1 + 0.009, sz * w), Vec3.init(0.022, 0.008, 0.022), 0.002, frame_s, frame_s);
        }
    };
    for ([_]struct { y: f32, r: f32 }{ .{ .y = y0, .r = rail_r }, .{ .y = y1, .r = rail_r }, .{ .y = 3.74, .r = mid_r } }) |bar| {
        for ([_]f32{ -1, 1 }) |sd| {
            try m.addBoxBeveled(Vec3.init(0, bar.y, sd * w), Vec3.init(w, bar.r, bar.r), b_sm, frame_s, frame_s);
            try m.addBoxBeveled(Vec3.init(sd * w, bar.y, 0), Vec3.init(bar.r, bar.r, w), b_sm, frame_s, frame_s);
        }
    }
    try m.addBoxBeveled(Vec3.init(0, y1, 0), Vec3.init(w, 0.011, 0.011), b_sm, frame_s, frame_s);
    try m.addBoxBeveled(Vec3.init(0, y1, 0), Vec3.init(0.011, 0.011, w), b_sm, frame_s, frame_s);
    try m.addBoxBeveled(Vec3.init(0, y1 + 0.002, 0), Vec3.init(0.032, 0.014, 0.032), b_sm, frame_s, frame_s);
    if (lod == 0) {
        for ([_]f32{ -1, 1 }) |sd| {
            try m.addBoxBeveled(Vec3.init(0, yc, sd * w), Vec3.init(mid_r, h, mid_r), 0.002, frame_s, frame_s);
            try m.addBoxBeveled(Vec3.init(sd * w, yc, 0), Vec3.init(mid_r, h, mid_r), 0.002, frame_s, frame_s);
        }
        const g_in = w - 0.145;
        const g_lo = w - 0.115;
        for ([_]f32{ -1, 1 }) |sx| for ([_]f32{ -1, 1 }) |sz| {
            try ops.addBeam(m, Vec3.init(sx * w, y1 - 0.028, sz * g_in), Vec3.init(sx * g_in, y1 - 0.028, sz * w), 0.014, 0.012, Vec3.init(0, 1, 0), frame_s);
            try ops.addBeam(m, Vec3.init(sx * w, y0 + 0.024, sz * g_lo), Vec3.init(sx * g_lo, y0 + 0.024, sz * w), 0.012, 0.010, Vec3.init(0, 1, 0), frame_s);
        };
    }

    const glass_s: Surf = .{ .mat = .celadon, .band = null, .ao = 1.0, .edge = 0.52 };
    try m.addBox(Vec3.init(0, yc, 0), Vec3.init(w - 0.013, h - 0.010, w - 0.013), glass_s, glass_s);

    const core_s: Surf = .{ .mat = .team_glow, .band = null, .bone = 1, .ao = 1.0 };
    const core_hi: Surf = .{ .mat = .lumen, .band = null, .bone = 1, .ao = 1.0 };
    const gimbal_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.5, .bone = 1, .ao = 0.94, .edge = 0.68 };
    try addFacetedCrystal(m, Vec3.init(0, 0, 0), 0.092, 0.042, 0.172, 8, core_s);
    try addBipyramid(m, Vec3.init(0, 0, 0), 0.056, 0.112, 6, core_hi);
    try ops.addArcRing(m, .{ .x = 0, .y = 0 }, 0.096, 0.114, 0, std.math.tau, -0.014, 0.014, 8, gimbal_s, gimbal_s);

    const brace_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.6, .bone = 2, .ao = 0.94, .edge = 0.64 };
    try m.addBox(Vec3.init(0, 0, 0), Vec3.init(0.36, 0.010, 0.012), brace_s, brace_s);
    try m.addBox(Vec3.init(0, 0, 0), Vec3.init(0.012, 0.010, 0.36), brace_s, brace_s);
    try m.addBox(Vec3.init(0, 0, 0), Vec3.init(0.042, 0.016, 0.042), brace_s, brace_s);
    try ops.addArcRing(m, .{ .x = 0, .y = 0 }, 0.215, 0.252, 0, std.math.tau, -0.011, 0.011, 8, brace_s, brace_s);
}

fn buildBarracks(m: *CadMesh, lod: usize) !void {
    const bev: f32 = if (lod == 0) 0.022 else 0.0;
    const conc_side: Surf = .{ .mat = .blade, .band = .concrete_panel, .u_scale = 1.60, .ao = 0.96 };
    const conc_curb: Surf = .{ .mat = .blade, .band = .concrete_curb, .u_scale = 1.50, .ao = 0.98 };
    const slab_side: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 1.80, .ao = 0.98 };
    const slab_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 1.80, .ao = 1.00 };
    const steel_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.05, .ao = 0.93, .edge = 0.64 };
    const deck_s: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.00, .ao = 0.84 };
    const glass_s: Surf = .{ .mat = .porcelain, .band = null, .ao = 0.98, .edge = 0.62 };
    const obs_s: Surf = .{ .mat = .lacquer, .band = null, .ao = 0.96, .edge = 0.74, .rough_override = 0.06 };
    const obs_hi: Surf = .{ .mat = .lacquer, .band = null, .ao = 1.00, .edge = 0.84, .rough_override = 0.05 };
    const tm_s: Surf = .{ .mat = .team_glow, .band = null, .ao = 1.0 };
    const lumen_s: Surf = .{ .mat = .lumen, .band = null, .ao = 1.0 };

    const v0 = m.verts.items.len;
    try m.addBoxBeveled(Vec3.init(0, 0.065, 0), Vec3.init(0.96, 0.065, 1.86), bev * 0.75, conc_curb, conc_curb);
    m.applyGroundAO(v0, 0.0, 0.14, 0.72);
    try m.addBoxBeveled(Vec3.init(-0.05, 0.146, 0), Vec3.init(0.84, 0.022, 1.66), bev * 0.45, conc_side, slab_top);
    for ([_]f32{ -1, 1 }) |sx| for ([_]f32{ -1, 1 }) |sz| {
        try m.addBoxBeveled(Vec3.init(sx * 0.86, 0.112, sz * 1.74), Vec3.init(0.095, 0.052, 0.095), bev * 0.35, steel_s, steel_s);
    };

    for ([_]f32{ -1.42, 1.42 }) |pz| {
        const vp = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(-0.44, 0.19, pz), Vec3.init(0.37, 0.055, 0.31), bev * 0.5, conc_curb, conc_curb);
        try m.addBoxBeveled(Vec3.init(-0.44, 0.86, pz), Vec3.init(0.305, 0.74, 0.245), bev, conc_side, conc_curb);
        m.applyGroundAO(vp, 0.14, 0.45, 0.74);
        try m.addBoxBeveled(Vec3.init(-0.44, 1.545, pz), Vec3.init(0.325, 0.022, 0.265), bev * 0.3, steel_s, steel_s);
        try ops.addIBeam(
            m,
            Vec3.init(-0.16, 0.26, pz),
            Vec3.init(0.34, 1.52, pz),
            0.14,
            0.18,
            0.026,
            Vec3.init(0, 1, 0),
            steel_s,
        );
    }
    if (lod == 0) {
        try ops.addIBeam(m, Vec3.init(-0.56, 1.44, -1.20), Vec3.init(-0.56, 1.44, 1.20), 0.12, 0.14, 0.022, Vec3.init(0, 1, 0), steel_s);
    }

    try m.addBoxBeveled(Vec3.init(-0.04, 1.68, 0), Vec3.init(0.68, 0.112, 2.00), bev, slab_side, slab_top);
    try m.addBoxBeveled(Vec3.init(-0.64, 1.825, 0), Vec3.init(0.08, 0.038, 1.98), bev * 0.4, slab_side, slab_top);
    for ([_]f32{ -1.92, 1.92 }) |sz| {
        try m.addBoxBeveled(Vec3.init(-0.04, 1.822, sz), Vec3.init(0.64, 0.032, 0.075), bev * 0.35, slab_side, slab_top);
    }
    try m.addBox(Vec3.init(0.48, 1.556, 0), Vec3.init(0.056, 0.016, 1.92), deck_s, deck_s);
    const led_s: Surf = .{ .mat = .lamp, .band = null, .ao = 1.0 };
    try m.addBox(Vec3.init(0.50, 1.540, 0), Vec3.init(0.022, 0.012, 1.90), led_s, led_s);

    try m.addBoxBeveled(Vec3.init(0.16, 0.192, 0), Vec3.init(0.58, 0.042, 0.90), bev * 0.4, deck_s, deck_s);
    try m.addBox(Vec3.init(0.16, 0.238, 0), Vec3.init(0.44, 0.014, 0.68), glass_s, glass_s);
    if (lod == 0) {
        for ([_]f32{ -0.45, 0.45 }) |ox| try m.addBox(Vec3.init(0.16 + ox, 0.244, 0), Vec3.init(0.014, 0.012, 0.69), steel_s, steel_s);
        for ([_]f32{ -0.69, 0.69 }) |oz| try m.addBox(Vec3.init(0.16, 0.244, oz), Vec3.init(0.46, 0.012, 0.014), steel_s, steel_s);
    }
    try m.addBox(Vec3.init(0.74, 0.195, 0), Vec3.init(0.026, 0.016, 1.02), tm_s, tm_s);

    const cx: f32 = 0.16;
    try ops.addCylinder(m, .{ .x = cx, .y = 0 }, 0.23, 0.33, 0.29, 0.24, 8, 0.016, steel_s, steel_s);
    if (lod == 0) {
        for (0..4) |ci| {
            const ang = (@as(f32, @floatFromInt(ci)) + 0.5) * std.math.tau * 0.25;
            try addAnchorClaw(m, Vec3.init(cx, 0.0, 0.0), ang, 0.21, 0.34, 0.24, 0.33, 0.47, 0.028, steel_s);
        }
    }

    const p_tiers = [4]struct { y: f32, rx: f32, rz: f32 }{
        .{ .y = 0.24, .rx = 0.19, .rz = 0.24 },
        .{ .y = 0.44, .rx = 0.25, .rz = 0.33 },
        .{ .y = 0.94, .rx = 0.15, .rz = 0.20 },
        .{ .y = 1.19, .rx = 0.00, .rz = 0.00 },
    };
    const p_segs: usize = 8;
    for (0..p_tiers.len - 1) |ti| {
        const t0 = p_tiers[ti];
        const t1 = p_tiers[ti + 1];
        const s = if (ti >= 1) obs_hi else obs_s;
        for (0..p_segs) |i| {
            const a0 = (@as(f32, @floatFromInt(i)) + 0.5) * std.math.tau / @as(f32, @floatFromInt(p_segs));
            const a1 = (@as(f32, @floatFromInt(i + 1)) + 0.5) * std.math.tau / @as(f32, @floatFromInt(p_segs));
            const mid_a = (a0 + a1) * 0.5;
            const is_slot = (ti == 1) and @abs(@cos(mid_a)) > 0.82;
            const inset: f32 = if (is_slot) 0.74 else 1.0;
            const face_s = if (is_slot) glass_s else s;
            const p00 = Vec3.init(cx + @cos(a0) * t0.rx, t0.y, @sin(a0) * t0.rz);
            const p10 = Vec3.init(cx + @cos(a1) * t0.rx, t0.y, @sin(a1) * t0.rz);
            const q00 = Vec3.init(cx + @cos(a0) * t0.rx * inset, t0.y, @sin(a0) * t0.rz * inset);
            const q10 = Vec3.init(cx + @cos(a1) * t0.rx * inset, t0.y, @sin(a1) * t0.rz * inset);
            if (t1.rx < 0.001) {
                const apex = Vec3.init(cx, t1.y, 0);
                try m.addTri(q10, q00, apex, .{ 0, 1 }, .{ 1, 1 }, .{ 0.5, 0 }, face_s);
            } else {
                const q01 = Vec3.init(cx + @cos(a0) * t1.rx * inset, t1.y, @sin(a0) * t1.rz * inset);
                const q11 = Vec3.init(cx + @cos(a1) * t1.rx * inset, t1.y, @sin(a1) * t1.rz * inset);
                try m.addQuad(q10, q00, q01, q11, face_s);
                if (is_slot) {
                    const o01 = Vec3.init(cx + @cos(a0) * t1.rx, t1.y, @sin(a0) * t1.rz);
                    const o11 = Vec3.init(cx + @cos(a1) * t1.rx, t1.y, @sin(a1) * t1.rz);
                    try m.addQuad(p00, q00, q01, o01, obs_hi);
                    try m.addQuad(q10, p10, o11, q11, obs_hi);
                    try m.addQuad(q11, q01, o01, o11, obs_hi);
                    try m.addQuad(p10, p00, q00, q10, obs_hi);
                }
            }
        }
    }
    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const x_tm = cx + sd * 0.202;
        const x_hi = cx + sd * 0.212;
        const x_top = cx + sd * 0.121;
        const x_top_hi = cx + sd * 0.129;
        if (sd > 0) {
            try m.addQuad(Vec3.init(x_tm, 0.42, 0.056), Vec3.init(x_tm, 0.42, -0.056), Vec3.init(x_top, 0.96, -0.036), Vec3.init(x_top, 0.96, 0.036), tm_s);
            try m.addQuad(Vec3.init(x_hi, 0.46, 0.020), Vec3.init(x_hi, 0.46, -0.020), Vec3.init(x_top_hi, 0.92, -0.012), Vec3.init(x_top_hi, 0.92, 0.012), lumen_s);
        } else {
            try m.addQuad(Vec3.init(x_tm, 0.42, -0.056), Vec3.init(x_tm, 0.42, 0.056), Vec3.init(x_top, 0.96, 0.036), Vec3.init(x_top, 0.96, -0.036), tm_s);
            try m.addQuad(Vec3.init(x_hi, 0.46, -0.020), Vec3.init(x_hi, 0.46, 0.020), Vec3.init(x_top_hi, 0.92, 0.012), Vec3.init(x_top_hi, 0.92, -0.012), lumen_s);
        }
    }
}

fn buildCore(m: *CadMesh, lod: usize) !void {
    const obs_lo: Surf = .{ .mat = .lacquer, .band = null, .ao = 0.94, .edge = 0.72, .rough_override = 0.07 };
    const obs_mid: Surf = .{ .mat = .lacquer, .band = null, .ao = 0.98, .edge = 0.80, .rough_override = 0.06 };
    const obs_hi: Surf = .{ .mat = .lacquer, .band = null, .ao = 1.00, .edge = 0.88, .rough_override = 0.05 };
    const glass_s: Surf = .{ .mat = .porcelain, .band = null, .ao = 0.98, .edge = 0.66 };
    const metal_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.70, .ao = 0.94, .edge = 0.70 };
    const lumen_s: Surf = .{ .mat = .lumen, .band = null, .ao = 1.0 };
    const team_s: Surf = .{ .mat = .team_glow, .band = null, .ao = 1.0 };

    const tiers = [6]struct { y: f32, rx: f32, rz: f32 }{
        .{ .y = -0.38, .rx = 0.56, .rz = 0.50 },
        .{ .y = 0.36, .rx = 0.84, .rz = 0.75 },
        .{ .y = 1.06, .rx = 0.94, .rz = 0.84 },
        .{ .y = 1.38, .rx = 0.87, .rz = 0.78 },
        .{ .y = 3.28, .rx = 0.41, .rz = 0.36 },
        .{ .y = 4.68, .rx = 0.00, .rz = 0.00 },
    };
    const segs: usize = 8;
    for (0..tiers.len - 1) |ti| {
        const t0 = tiers[ti];
        const t1 = tiers[ti + 1];
        const s = if (ti >= 3) obs_hi else if (ti >= 1) obs_mid else obs_lo;
        for (0..segs) |i| {
            const a0 = (@as(f32, @floatFromInt(i)) + 0.5) * std.math.tau / @as(f32, @floatFromInt(segs));
            const a1 = (@as(f32, @floatFromInt(i + 1)) + 0.5) * std.math.tau / @as(f32, @floatFromInt(segs));
            const p00 = Vec3.init(@cos(a0) * t0.rx, t0.y, @sin(a0) * t0.rz);
            const p10 = Vec3.init(@cos(a1) * t0.rx, t0.y, @sin(a1) * t0.rz);
            const mid_a = (a0 + a1) * 0.5;
            const is_window = (ti >= 1 and ti <= 3) and @abs(@sin(mid_a)) > 0.82;
            const face_s = if (is_window) glass_s else s;
            const inset: f32 = if (is_window) 0.74 else 1.0;
            const q00 = Vec3.init(p00.x * inset, t0.y, p00.z * inset);
            const q10 = Vec3.init(p10.x * inset, t0.y, p10.z * inset);
            if (t1.rx < 0.001) {
                const apex = Vec3.init(0, t1.y, 0);
                try m.addTri(q10, q00, apex, .{ 0, 1 }, .{ 1, 1 }, .{ 0.5, 0 }, face_s);
            } else {
                const q01 = Vec3.init(@cos(a0) * t1.rx * inset, t1.y, @sin(a0) * t1.rz * inset);
                const q11 = Vec3.init(@cos(a1) * t1.rx * inset, t1.y, @sin(a1) * t1.rz * inset);
                try m.addQuad(q10, q00, q01, q11, face_s);
                if (is_window) {
                    const o01 = Vec3.init(@cos(a0) * t1.rx, t1.y, @sin(a0) * t1.rz);
                    const o11 = Vec3.init(@cos(a1) * t1.rx, t1.y, @sin(a1) * t1.rz);
                    try m.addQuad(p00, q00, q01, o01, obs_hi);
                    try m.addQuad(q10, p10, o11, q11, obs_hi);
                    if (ti == 1) try m.addQuad(p10, p00, q00, q10, obs_hi);
                    if (ti == 3) try m.addQuad(q11, q01, o01, o11, obs_hi);
                }
            }
        }
    }

    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const y_bot: f32 = 0.88;
        const y_mid: f32 = 1.88;
        const y_top: f32 = 3.12;
        const zb = sd * 0.625;
        const zm = sd * 0.525;
        const zt = sd * 0.330;
        const zb_t = sd * 0.595;
        const zm_t = sd * 0.495;
        const zt_t = sd * 0.305;
        const w_in: f32 = 0.064;
        const w_tm: f32 = 0.132;
        if (sd > 0) {
            try m.addTri(Vec3.init(0, y_bot, zb), Vec3.init(w_in, y_mid, zm), Vec3.init(-w_in, y_mid, zm), .{ 0.5, 1 }, .{ 1, 0.5 }, .{ 0, 0.5 }, lumen_s);
            try m.addTri(Vec3.init(-w_in, y_mid, zm), Vec3.init(w_in, y_mid, zm), Vec3.init(0, y_top, zt), .{ 0, 0.5 }, .{ 1, 0.5 }, .{ 0.5, 0 }, lumen_s);
            try m.addTri(Vec3.init(0, y_bot + 0.08, zb_t), Vec3.init(w_tm, y_mid, zm_t), Vec3.init(-w_tm, y_mid, zm_t), .{ 0.5, 1 }, .{ 1, 0.5 }, .{ 0, 0.5 }, team_s);
            try m.addTri(Vec3.init(-w_tm, y_mid, zm_t), Vec3.init(w_tm, y_mid, zm_t), Vec3.init(0, y_top - 0.10, zt_t), .{ 0, 0.5 }, .{ 1, 0.5 }, .{ 0.5, 0 }, team_s);
        } else {
            try m.addTri(Vec3.init(0, y_bot, zb), Vec3.init(-w_in, y_mid, zm), Vec3.init(w_in, y_mid, zm), .{ 0.5, 1 }, .{ 1, 0.5 }, .{ 0, 0.5 }, lumen_s);
            try m.addTri(Vec3.init(w_in, y_mid, zm), Vec3.init(-w_in, y_mid, zm), Vec3.init(0, y_top, zt), .{ 0, 0.5 }, .{ 1, 0.5 }, .{ 0.5, 0 }, lumen_s);
            try m.addTri(Vec3.init(0, y_bot + 0.08, zb_t), Vec3.init(-w_tm, y_mid, zm_t), Vec3.init(w_tm, y_mid, zm_t), .{ 0.5, 1 }, .{ 1, 0.5 }, .{ 0, 0.5 }, team_s);
            try m.addTri(Vec3.init(w_tm, y_mid, zm_t), Vec3.init(-w_tm, y_mid, zm_t), Vec3.init(0, y_top - 0.10, zt_t), .{ 0, 0.5 }, .{ 1, 0.5 }, .{ 0.5, 0 }, team_s);
        }
    }

    try ops.addCylinder(m, .{ .x = 0, .y = 0 }, -0.04, 0.14, 0.82, 0.77, 8, 0.020, metal_s, metal_s);
    for (0..4) |ci| {
        const ang = (@as(f32, @floatFromInt(ci)) + 0.5) * std.math.tau * 0.25;
        try addAnchorClaw(m, Vec3.init(0, 0, 0), ang, 0.68, 1.12, -0.18, 0.16, 0.76, 0.085, metal_s);
        if (lod == 0) {
            const vb = m.verts.items.len;
            try m.addBoxBeveled(Vec3.init(0.95, 0.18, 0), Vec3.init(0.055, 0.042, 0.052), 0.008, metal_s, metal_s);
            m.transformRange(vb, Vec3.init(0, 0, 0), ang);
        }
    }
}

fn addAnchorClaw(
    m: *CadMesh,
    origin: Vec3,
    yaw: f32,
    r_in: f32,
    r_out: f32,
    y_bot: f32,
    y_mid: f32,
    y_tip: f32,
    half_w: f32,
    s: Surf,
) !void {
    const start_v = m.verts.items.len;
    var ridge_s = s;
    ridge_s.edge = @min(1.0, s.edge + 0.16);

    const hw_out = half_w * 1.18;
    const hw_mid = half_w * 0.92;
    const hw_tip = half_w * 0.34;
    const r_mid = r_out - (r_out - r_in) * 0.16;
    const r_tip = r_in + (r_out - r_in) * 0.08;

    const ib_l = Vec3.init(r_in, y_bot, -half_w);
    const ib_r = Vec3.init(r_in, y_bot, half_w);
    const im_l = Vec3.init(r_in, y_mid, -half_w);
    const im_r = Vec3.init(r_in, y_mid, half_w);
    const it_l = Vec3.init(r_tip, y_tip, -hw_tip);
    const it_r = Vec3.init(r_tip, y_tip, hw_tip);

    const ob_l = Vec3.init(r_out, y_bot, -hw_out);
    const ob_r = Vec3.init(r_out, y_bot, hw_out);
    const om_l = Vec3.init(r_mid, y_mid, -hw_mid);
    const om_r = Vec3.init(r_mid, y_mid, hw_mid);

    try m.addQuad(ob_r, ob_l, om_l, om_r, s);
    try m.addQuad(om_r, om_l, it_l, it_r, ridge_s);
    try m.addQuad(ib_r, ob_r, om_r, im_r, s);
    try m.addTri(im_r, om_r, it_r, .{ 0, 1 }, .{ 1, 1 }, .{ 0.2, 0 }, s);
    try m.addQuad(ob_l, ib_l, im_l, om_l, s);
    try m.addTri(om_l, im_l, it_l, .{ 0, 1 }, .{ 1, 1 }, .{ 0.8, 0 }, s);
    try m.addQuad(ib_l, ib_r, it_r, it_l, s);

    m.transformRange(start_v, origin, yaw);
}

fn addBipyramid(m: *CadMesh, center: Vec3, r: f32, h: f32, segs: usize, s: Surf) !void {
    const top = Vec3.init(center.x, center.y + h, center.z);
    const bot = Vec3.init(center.x, center.y - h, center.z);
    for (0..segs) |i| {
        const a0 = @as(f32, @floatFromInt(i)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const a1 = @as(f32, @floatFromInt(i + 1)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const p0 = Vec3.init(center.x + @cos(a0) * r, center.y, center.z + @sin(a0) * r);
        const p1 = Vec3.init(center.x + @cos(a1) * r, center.y, center.z + @sin(a1) * r);
        try m.addTri(p1, p0, top, .{ 0, 1 }, .{ 1, 1 }, .{ 0.5, 0 }, s);
        try m.addTri(p0, p1, bot, .{ 0, 0 }, .{ 1, 0 }, .{ 0.5, 1 }, s);
    }
}

fn addFacetedCrystal(m: *CadMesh, center: Vec3, r: f32, belt_h: f32, tip_h: f32, segs: usize, s: Surf) !void {
    const top = Vec3.init(center.x, center.y + tip_h, center.z);
    const bot = Vec3.init(center.x, center.y - tip_h, center.z);
    for (0..segs) |i| {
        const a0 = @as(f32, @floatFromInt(i)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const a1 = @as(f32, @floatFromInt(i + 1)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const b0 = Vec3.init(center.x + @cos(a0) * r, center.y - belt_h, center.z + @sin(a0) * r);
        const b1 = Vec3.init(center.x + @cos(a1) * r, center.y - belt_h, center.z + @sin(a1) * r);
        const t0 = Vec3.init(center.x + @cos(a0) * r, center.y + belt_h, center.z + @sin(a0) * r);
        const t1 = Vec3.init(center.x + @cos(a1) * r, center.y + belt_h, center.z + @sin(a1) * r);
        try m.addQuad(b1, b0, t0, t1, s);
        try m.addTri(t1, t0, top, .{ 0, 1 }, .{ 1, 1 }, .{ 0.5, 0 }, s);
        try m.addTri(b0, b1, bot, .{ 0, 0 }, .{ 1, 0 }, .{ 0.5, 1 }, s);
    }
}
