const std = @import("std");
const assets = @import("../assets.zig");
const mesh_mod = @import("mesh.zig");
const ops = @import("ops.zig");
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;
const Vec3 = mesh_mod.Vec3;
const v3 = ops.v3;
const bm = ops.bm;
const ibm = ops.ibm;
const srf = mesh_mod.sf;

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
    const conc_side = srf(.blade, .concrete_panel, 1.24, 0.96);
    const conc_top = srf(.blade, .concrete_curb, 1.24, 1.00);
    const cap_s = srf(.clay, .concrete_curb, 1.10, 0.95);
    const lug_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.72, .ao = 0.92, .edge = 0.64 };
    const neck_s = srf(.lacquer, .tech_panel, 0.90, 0.58);
    const flute_s = srf(.bough, .fluted_steel, 1.147, 0.98);
    const flute_top = srf(.bough, .tech_panel, 0.96, 0.88);
    const frame_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.85, .ao = 0.96, .edge = 0.66 };
    const glass_s: Surf = .{ .mat = .celadon, .band = null, .ao = 1.0, .edge = 0.52 };
    const core_s: Surf = .{ .mat = .team_glow, .band = null, .bone = 1, .ao = 1.0 };
    const core_hi: Surf = .{ .mat = .lumen, .band = null, .bone = 1, .ao = 1.0 };
    const gimbal_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.5, .bone = 1, .ao = 0.94, .edge = 0.68 };
    const brace_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.6, .bone = 2, .ao = 0.94, .edge = 0.64 };
    const v0 = m.verts.items.len;
    try m.addBoxBeveled(v3(0, 0.105, 0), v3(0.68, 0.105, 0.68), bev, conc_side, conc_top);
    m.applyGroundAO(v0, 0.0, 0.22, 0.70);
    try ops.addBoxes(m, &.{ ops.bx(0, 0.288, 0, 0.58, 0.078, 0.58, cap_s, conc_top, bev * 0.85), ops.bx(0, 0.377, 0, 0.518, 0.012, 0.518, cap_s, null, bev * 0.35) });
    for ([_]f32{ -1, 1 }) |sx| for ([_]f32{ -1, 1 }) |sz| {
        const vl = m.verts.items.len;
        try m.addBoxBeveled(v3(sx * 0.605, 0.195, sz * 0.605), v3(0.080, 0.108, 0.080), bev * 0.45, lug_s, lug_s);
        m.applyGroundAO(vl, 0.08, 0.16, 0.74);
        if (lod == 0) try m.addBoxBeveled(v3(sx * 0.568, 0.318, sz * 0.568), v3(0.048, 0.022, 0.048), 0.004, lug_s, lug_s);
    };
    try m.addBoxBeveled(v3(0, 0.414, 0), v3(0.446, 0.028, 0.446), bev * 0.35, neck_s, neck_s);
    const w: f32 = 0.48;
    const vs = m.verts.items.len;
    try m.addBoxBeveled(v3(0, 1.875, 0), v3(w, 1.445, w), if (lod == 0) 0.014 else 0.0, flute_s, flute_top);
    m.applyGroundAO(vs, 0.43, 0.36, 0.78);
    const h: f32 = 0.405;
    const yc: f32 = 3.73;
    const y0 = yc - h;
    const y1 = yc + h;
    const b_sm: f32 = if (lod == 0) 0.003 else 0.0;
    for ([_]f32{ -1, 1 }) |sx| for ([_]f32{ -1, 1 }) |sz| {
        try m.addBoxBeveled(v3(sx * w, yc, sz * w), v3(0.0155, h + 0.013, 0.0155), b_sm, frame_s, frame_s);
        if (lod == 0) try m.addBoxBeveled(v3(sx * w, y1 + 0.009, sz * w), v3(0.022, 0.008, 0.022), 0.002, frame_s, frame_s);
    };
    for ([3][2]f32{ .{ y0, 0.013 }, .{ y1, 0.013 }, .{ 3.74, 0.009 } }) |bar| for ([_]f32{ -1, 1 }) |sd| {
        try m.addBoxBeveled(v3(0, bar[0], sd * w), v3(w, bar[1], bar[1]), b_sm, frame_s, frame_s);
        try m.addBoxBeveled(v3(sd * w, bar[0], 0), v3(bar[1], bar[1], w), b_sm, frame_s, frame_s);
    };
    try ops.addBoxes(m, &.{ ops.bx(0, y1, 0, w, 0.011, 0.011, frame_s, null, b_sm), ops.bx(0, y1, 0, 0.011, 0.011, w, frame_s, null, b_sm), ops.bx(0, y1 + 0.002, 0, 0.032, 0.014, 0.032, frame_s, null, b_sm) });
    if (lod == 0) {
        for ([_]f32{ -1, 1 }) |sd| {
            try m.addBoxBeveled(v3(0, yc, sd * w), v3(0.009, h, 0.009), 0.002, frame_s, frame_s);
            try m.addBoxBeveled(v3(sd * w, yc, 0), v3(0.009, h, 0.009), 0.002, frame_s, frame_s);
        }
        for ([_]f32{ -1, 1 }) |sx| for ([_]f32{ -1, 1 }) |sz| {
            try bm(m, v3(sx * w, y1 - 0.028, sz * (w - 0.145)), v3(sx * (w - 0.145), y1 - 0.028, sz * w), 0.014, 0.012, frame_s);
            try bm(m, v3(sx * w, y0 + 0.024, sz * (w - 0.115)), v3(sx * (w - 0.115), y0 + 0.024, sz * w), 0.012, 0.010, frame_s);
        };
    }
    try m.addBox(v3(0, yc, 0), v3(w - 0.013, h - 0.010, w - 0.013), glass_s, glass_s);
    try addCrystal(m, v3(0, 0, 0), 0.092, 0.042, 0.172, 8, core_s);
    try addCrystal(m, v3(0, 0, 0), 0.056, 0.0, 0.112, 6, core_hi);
    try ops.addArcRing(m, .{ .x = 0, .y = 0 }, 0.096, 0.114, 0, std.math.tau, -0.014, 0.014, 8, gimbal_s, gimbal_s);
    try ops.addBoxes(m, &.{ ops.bx(0, 0, 0, 0.36, 0.010, 0.012, brace_s, null, 0), ops.bx(0, 0, 0, 0.012, 0.010, 0.36, brace_s, null, 0), ops.bx(0, 0, 0, 0.042, 0.016, 0.042, brace_s, null, 0) });
    try ops.addArcRing(m, .{ .x = 0, .y = 0 }, 0.215, 0.252, 0, std.math.tau, -0.011, 0.011, 8, brace_s, brace_s);
}

fn buildBarracks(m: *CadMesh, lod: usize) !void {
    const bev: f32 = if (lod == 0) 0.022 else 0.0;
    const conc_side = srf(.blade, .concrete_panel, 1.60, 0.96);
    const conc_curb = srf(.blade, .concrete_curb, 1.50, 0.98);
    const slab_side = srf(.clay, .concrete_curb, 1.80, 0.98);
    const slab_top = srf(.clay, .concrete_panel, 1.80, 1.00);
    const steel_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.05, .ao = 0.93, .edge = 0.64 };
    const deck_s = srf(.lacquer, .tech_panel, 1.00, 0.84);
    const glass_s: Surf = .{ .mat = .porcelain, .band = null, .ao = 0.98, .edge = 0.62 };
    const obs_s: Surf = .{ .mat = .lacquer, .band = null, .ao = 0.96, .edge = 0.74, .rough_override = 0.06 };
    const obs_hi: Surf = .{ .mat = .lacquer, .band = null, .ao = 1.00, .edge = 0.84, .rough_override = 0.05 };
    const tm_s = srf(.team_glow, null, 1.0, 1.0);
    const lumen_s = srf(.lumen, null, 1.0, 1.0);
    const led_s = srf(.lamp, null, 1.0, 1.0);
    const v0 = m.verts.items.len;
    try m.addBoxBeveled(v3(0, 0.065, 0), v3(0.96, 0.065, 1.86), bev * 0.75, conc_curb, conc_curb);
    m.applyGroundAO(v0, 0.0, 0.14, 0.72);
    try m.addBoxBeveled(v3(-0.05, 0.146, 0), v3(0.84, 0.022, 1.66), bev * 0.45, conc_side, slab_top);
    for ([_]f32{ -1, 1 }) |sx| for ([_]f32{ -1, 1 }) |sz| try m.addBoxBeveled(v3(sx * 0.86, 0.112, sz * 1.74), v3(0.095, 0.052, 0.095), bev * 0.35, steel_s, steel_s);
    for ([_]f32{ -1.42, 1.42 }) |pz| {
        const vp = m.verts.items.len;
        try m.addBoxBeveled(v3(-0.44, 0.19, pz), v3(0.37, 0.055, 0.31), bev * 0.5, conc_curb, conc_curb);
        try m.addBoxBeveled(v3(-0.44, 0.86, pz), v3(0.305, 0.74, 0.245), bev, conc_side, conc_curb);
        m.applyGroundAO(vp, 0.14, 0.45, 0.74);
        try m.addBoxBeveled(v3(-0.44, 1.545, pz), v3(0.325, 0.022, 0.265), bev * 0.3, steel_s, steel_s);
        try ibm(m, v3(-0.16, 0.26, pz), v3(0.34, 1.52, pz), 0.14, 0.18, 0.026, steel_s);
    }
    if (lod == 0) try ibm(m, v3(-0.56, 1.44, -1.20), v3(-0.56, 1.44, 1.20), 0.12, 0.14, 0.022, steel_s);
    try ops.addBoxes(m, &.{
        ops.bx(-0.04, 1.68, 0, 0.68, 0.112, 2.00, slab_side, slab_top, bev),
        ops.bx(-0.64, 1.825, 0, 0.08, 0.038, 1.98, slab_side, slab_top, bev * 0.4),
        ops.bx(-0.04, 1.822, -1.92, 0.64, 0.032, 0.075, slab_side, slab_top, bev * 0.35),
        ops.bx(-0.04, 1.822, 1.92, 0.64, 0.032, 0.075, slab_side, slab_top, bev * 0.35),
        ops.bx(0.48, 1.556, 0, 0.056, 0.016, 1.92, deck_s, null, 0),
        ops.bx(0.50, 1.540, 0, 0.022, 0.012, 1.90, led_s, null, 0),
        ops.bx(0.16, 0.192, 0, 0.58, 0.042, 0.90, deck_s, null, bev * 0.4),
        ops.bx(0.16, 0.238, 0, 0.44, 0.014, 0.68, glass_s, null, 0),
    });
    if (lod == 0) try ops.addBoxes(m, &.{ ops.bx(0.16 - 0.45, 0.244, 0, 0.014, 0.012, 0.69, steel_s, null, 0), ops.bx(0.16 + 0.45, 0.244, 0, 0.014, 0.012, 0.69, steel_s, null, 0), ops.bx(0.16, 0.244, -0.69, 0.46, 0.012, 0.014, steel_s, null, 0), ops.bx(0.16, 0.244, 0.69, 0.46, 0.012, 0.014, steel_s, null, 0) });
    const cx: f32 = 0.16;
    try m.addBox(v3(0.74, 0.195, 0), v3(0.026, 0.016, 1.02), tm_s, tm_s);
    try ops.addCylinder(m, .{ .x = cx, .y = 0 }, 0.23, 0.33, 0.29, 0.24, 8, 0.016, steel_s, steel_s);
    if (lod == 0) for (0..4) |ci| try addAnchorClaw(m, v3(cx, 0, 0), (@as(f32, @floatFromInt(ci)) + 0.5) * std.math.tau * 0.25, 0.21, 0.34, 0.24, 0.33, 0.47, 0.028, steel_s);
    try addOctaShell(m, cx, &.{ .{ .y = 0.24, .rx = 0.19, .rz = 0.24 }, .{ .y = 0.44, .rx = 0.25, .rz = 0.33 }, .{ .y = 0.94, .rx = 0.15, .rz = 0.20 }, .{ .y = 1.19, .rx = 0, .rz = 0 } }, false, obs_s, obs_s, obs_hi, glass_s);
    for ([_]f32{ -1.0, 1.0 }) |sd| {
        try m.addQuad(v3(cx + sd * 0.202, 0.42, sd * 0.056), v3(cx + sd * 0.202, 0.42, -sd * 0.056), v3(cx + sd * 0.121, 0.96, -sd * 0.036), v3(cx + sd * 0.121, 0.96, sd * 0.036), tm_s);
        try m.addQuad(v3(cx + sd * 0.212, 0.46, sd * 0.020), v3(cx + sd * 0.212, 0.46, -sd * 0.020), v3(cx + sd * 0.129, 0.92, -sd * 0.012), v3(cx + sd * 0.129, 0.92, sd * 0.012), lumen_s);
    }
}

fn buildCore(m: *CadMesh, lod: usize) !void {
    const obs_lo: Surf = .{ .mat = .lacquer, .band = null, .ao = 0.94, .edge = 0.72, .rough_override = 0.07 };
    const obs_mid: Surf = .{ .mat = .lacquer, .band = null, .ao = 0.98, .edge = 0.80, .rough_override = 0.06 };
    const obs_hi: Surf = .{ .mat = .lacquer, .band = null, .ao = 1.00, .edge = 0.88, .rough_override = 0.05 };
    const glass_s: Surf = .{ .mat = .porcelain, .band = null, .ao = 0.98, .edge = 0.66 };
    const metal_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.70, .ao = 0.94, .edge = 0.70 };
    const lumen_s = srf(.lumen, null, 1.0, 1.0);
    const team_s = srf(.team_glow, null, 1.0, 1.0);
    try addOctaShell(m, 0.0, &.{ .{ .y = -0.38, .rx = 0.56, .rz = 0.50 }, .{ .y = 0.36, .rx = 0.84, .rz = 0.75 }, .{ .y = 1.06, .rx = 0.94, .rz = 0.84 }, .{ .y = 1.38, .rx = 0.87, .rz = 0.78 }, .{ .y = 3.28, .rx = 0.41, .rz = 0.36 }, .{ .y = 4.68, .rx = 0, .rz = 0 } }, true, obs_lo, obs_mid, obs_hi, glass_s);
    for ([_]f32{ -1.0, 1.0 }) |sd| {
        for ([2]struct { yb: f32, yt: f32, zb: f32, zm: f32, zt: f32, w: f32, s: Surf }{
            .{ .yb = 0.88, .yt = 3.12, .zb = 0.625, .zm = 0.525, .zt = 0.330, .w = 0.064, .s = lumen_s },
            .{ .yb = 0.96, .yt = 3.02, .zb = 0.595, .zm = 0.495, .zt = 0.305, .w = 0.132, .s = team_s },
        }) |d| {
            try m.addTri(v3(0, d.yb, sd * d.zb), v3(sd * d.w, 1.88, sd * d.zm), v3(-sd * d.w, 1.88, sd * d.zm), .{ 0.5, 1 }, .{ 1, 0.5 }, .{ 0, 0.5 }, d.s);
            try m.addTri(v3(-sd * d.w, 1.88, sd * d.zm), v3(sd * d.w, 1.88, sd * d.zm), v3(0, d.yt, sd * d.zt), .{ 0, 0.5 }, .{ 1, 0.5 }, .{ 0.5, 0 }, d.s);
        }
    }
    try ops.addCylinder(m, .{ .x = 0, .y = 0 }, -0.04, 0.14, 0.82, 0.77, 8, 0.020, metal_s, metal_s);
    for (0..4) |ci| {
        const ang = (@as(f32, @floatFromInt(ci)) + 0.5) * std.math.tau * 0.25;
        try addAnchorClaw(m, v3(0, 0, 0), ang, 0.68, 1.12, -0.18, 0.16, 0.76, 0.085, metal_s);
        if (lod == 0) try ops.xformBoxes(m, .{ .x = 0, .y = 0 }, 0, ang, &.{ops.bx(0.95, 0.18, 0, 0.055, 0.042, 0.052, metal_s, metal_s, 0.008)});
    }
}

const ShellTier = struct { y: f32, rx: f32, rz: f32 };
fn ringPt(cx: f32, ang: f32, t: ShellTier, inset: f32) Vec3 {
    return v3(cx + @cos(ang) * t.rx * inset, t.y, @sin(ang) * t.rz * inset);
}
fn addOctaShell(m: *CadMesh, cx: f32, tiers: []const ShellTier, is_core: bool, obs_lo: Surf, obs_mid: Surf, obs_hi: Surf, glass_s: Surf) !void {
    for (0..tiers.len - 1) |ti| {
        const t0 = tiers[ti];
        const t1 = tiers[ti + 1];
        const s = if (is_core) (if (ti >= 3) obs_hi else if (ti >= 1) obs_mid else obs_lo) else (if (ti >= 1) obs_hi else obs_lo);
        for (0..8) |i| {
            const a0 = (@as(f32, @floatFromInt(i)) + 0.5) * std.math.tau / 8.0;
            const a1 = (@as(f32, @floatFromInt(i + 1)) + 0.5) * std.math.tau / 8.0;
            const mid_a = (a0 + a1) * 0.5;
            const is_win = if (is_core) (ti >= 1 and ti <= 3) and @abs(@sin(mid_a)) > 0.82 else (ti == 1) and @abs(@cos(mid_a)) > 0.82;
            const inset: f32 = if (is_win) 0.74 else 1.0;
            const face_s = if (is_win) glass_s else s;
            const p00 = ringPt(cx, a0, t0, 1.0);
            const p10 = ringPt(cx, a1, t0, 1.0);
            const q00 = ringPt(cx, a0, t0, inset);
            const q10 = ringPt(cx, a1, t0, inset);
            if (t1.rx < 0.001) {
                try m.addTri(q10, q00, v3(cx, t1.y, 0), .{ 0, 1 }, .{ 1, 1 }, .{ 0.5, 0 }, face_s);
            } else {
                const q01 = ringPt(cx, a0, t1, inset);
                const q11 = ringPt(cx, a1, t1, inset);
                try m.addQuad(q10, q00, q01, q11, face_s);
                if (is_win) {
                    const o01 = ringPt(cx, a0, t1, 1.0);
                    const o11 = ringPt(cx, a1, t1, 1.0);
                    try m.addQuad(p00, q00, q01, o01, obs_hi);
                    try m.addQuad(q10, p10, o11, q11, obs_hi);
                    if (!is_core or ti == 3) try m.addQuad(q11, q01, o01, o11, obs_hi);
                    if (!is_core or ti == 1) try m.addQuad(p10, p00, q00, q10, obs_hi);
                }
            }
        }
    }
}

fn addAnchorClaw(m: *CadMesh, origin: Vec3, yaw: f32, r_in: f32, r_out: f32, y_bot: f32, y_mid: f32, y_tip: f32, half_w: f32, s: Surf) !void {
    const start_v = m.verts.items.len;
    var ridge_s = s;
    ridge_s.edge = @min(1.0, s.edge + 0.16);
    const r_mid = r_out - (r_out - r_in) * 0.16;
    const r_tip = r_in + (r_out - r_in) * 0.08;
    const ibl = v3(r_in, y_bot, -half_w);
    const ibr = v3(r_in, y_bot, half_w);
    const iml = v3(r_in, y_mid, -half_w);
    const imr = v3(r_in, y_mid, half_w);
    const itl = v3(r_tip, y_tip, -half_w * 0.34);
    const itr = v3(r_tip, y_tip, half_w * 0.34);
    const obl = v3(r_out, y_bot, -half_w * 1.18);
    const obr = v3(r_out, y_bot, half_w * 1.18);
    const oml = v3(r_mid, y_mid, -half_w * 0.92);
    const omr = v3(r_mid, y_mid, half_w * 0.92);
    try m.addQuad(obr, obl, oml, omr, s);
    try m.addQuad(omr, oml, itl, itr, ridge_s);
    try m.addQuad(ibr, obr, omr, imr, s);
    try m.addTri(imr, omr, itr, .{ 0, 1 }, .{ 1, 1 }, .{ 0.2, 0 }, s);
    try m.addQuad(obl, ibl, iml, oml, s);
    try m.addTri(oml, iml, itl, .{ 0, 1 }, .{ 1, 1 }, .{ 0.8, 0 }, s);
    try m.addQuad(ibl, ibr, itr, itl, s);
    m.transformRange(start_v, origin, yaw);
}

fn addCrystal(m: *CadMesh, center: Vec3, r: f32, belt_h: f32, tip_h: f32, segs: usize, s: Surf) !void {
    const top = v3(center.x, center.y + tip_h, center.z);
    const bot = v3(center.x, center.y - tip_h, center.z);
    for (0..segs) |i| {
        const a0 = @as(f32, @floatFromInt(i)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const a1 = @as(f32, @floatFromInt(i + 1)) * std.math.tau / @as(f32, @floatFromInt(segs));
        const b0 = v3(center.x + @cos(a0) * r, center.y - belt_h, center.z + @sin(a0) * r);
        const b1 = v3(center.x + @cos(a1) * r, center.y - belt_h, center.z + @sin(a1) * r);
        if (belt_h > 0.0001) {
            const t0 = v3(center.x + @cos(a0) * r, center.y + belt_h, center.z + @sin(a0) * r);
            const t1 = v3(center.x + @cos(a1) * r, center.y + belt_h, center.z + @sin(a1) * r);
            try m.addQuad(b1, b0, t0, t1, s);
            try m.addTri(t1, t0, top, .{ 0, 1 }, .{ 1, 1 }, .{ 0.5, 0 }, s);
        } else {
            try m.addTri(b1, b0, top, .{ 0, 1 }, .{ 1, 1 }, .{ 0.5, 0 }, s);
        }
        try m.addTri(b0, b1, bot, .{ 0, 0 }, .{ 1, 0 }, .{ 0.5, 1 }, s);
    }
}
