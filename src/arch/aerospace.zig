const std = @import("std");
const math = @import("math");
const T = @import("../sim/terrain.zig");
const mesh_mod = @import("mesh.zig");
const ops = @import("ops.zig");
const chunker = @import("chunker.zig");

const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;
const v3 = ops.v3;
const sim3 = ops.simP3;
const bm = ops.bm;

const s_aero_white: Surf = .{ .mat = .silk_pale, .band = .concrete_panel, .u_scale = 4.0, .ao = 1.00, .rough_override = 0.34, .metal_override = 0.16, .edge = 0.68 };
const s_aero_frame: Surf = .{ .mat = .silk_pale, .band = .structural_steel, .u_scale = 2.0, .ao = 0.98, .rough_override = 0.28, .metal_override = 0.62, .edge = 0.72 };
const s_solar_cell: Surf = .{ .mat = .grit, .band = .tech_panel, .u_scale = 1.1, .ao = 0.96, .rough_override = 0.12, .metal_override = 0.78, .edge = 0.55 };
const s_solar_dark: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.0, .ao = 0.90, .rough_override = 0.10, .metal_override = 0.72 };
const s_kapton_gold: Surf = .{ .mat = .gold, .band = null, .ao = 0.98, .rough_override = 0.24, .metal_override = 0.90, .edge = 0.70 };
const s_steel: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.4, .ao = 0.92 };
const s_dark_metal: Surf = .{ .mat = .soot, .band = .structural_steel, .u_scale = 1.2, .ao = 0.85, .rough_override = 0.36, .metal_override = 0.54 };
const s_tech: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.4, .ao = 0.84 };
const s_conc_pad: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 6.0, .ao = 0.96, .edge = 0.58 };
const s_conc_dark: Surf = .{ .mat = .stone, .band = .concrete_panel, .u_scale = 3.5, .ao = 0.88 };
const s_cable: Surf = .{ .mat = .soot, .band = null, .ao = 0.82, .rough_override = 0.40, .metal_override = 0.28 };
const s_beacon_blue: Surf = .{ .mat = .lumen, .band = null, .ao = 1.00 };
const s_beacon_red: Surf = .{ .mat = .ms_crimson, .band = null, .ao = 1.00 };

pub const sun_panel_yaw: f32 = 2.04;

pub fn addSolarPanelUnit(m: *CadMesh, world_base: Vec3, yaw: f32, panel_w: f32, panel_h: f32, pedestal_h: f32, tilt_rad: f32, with_pad: bool) !void {
    const vs_all = m.verts.items.len;
    const ch = @max(0.45, pedestal_h);
    if (with_pad) try ops.addBox5(m, v3(0, -0.14, 0), v3(panel_w * 0.34, 0.24, panel_h * 0.30), s_conc_dark, s_conc_pad);
    try ops.addBoxes(m, &.{ ops.b5(0, 0.14, 0, 0.24, 0.08, 0.24, s_dark_metal, s_steel), ops.b5(0, ch * 0.5 + 0.10, 0, 0.11, ch * 0.5, 0.11, s_steel, null), ops.b5(0, ch + 0.06, 0, 0.16, 0.09, 0.16, s_kapton_gold, null), ops.b5(0, ch + 0.15, 0, panel_w * 0.36, 0.06, 0.07, s_dark_metal, s_steel) });
    const vsw = m.verts.items.len;
    try ops.addFramedPanel(m, .{ .w = panel_w, .h = panel_h, .cols = @max(2, @min(6, @as(usize, @intFromFloat(@round(panel_w / 0.58))))), .rows = @max(2, @min(4, @as(usize, @intFromFloat(@round(panel_h / 0.62))))), .spine_w = 0.042, .back_s = s_dark_metal, .frame_s = s_aero_frame, .face_s = s_solar_cell, .face_back_s = s_solar_dark, .back_top_s = s_steel });
    ops.transformRange3D(m, vsw, v3(0, ch + 0.22, 0), 0.0, tilt_rad, 0.0);
    ops.transformRange3D(m, vs_all, world_base, yaw, 0.0, 0.0);
}

pub fn addWallSolarBay(m: *CadMesh, wall_pos: Vec2, fy: f32, yaw: f32, width: f32, depth: f32, is_red: bool) !void {
    const vs = m.verts.items.len;
    const hx = width * 0.5;
    const hz = depth * 0.5;
    const zc = hz - 0.12;
    try ops.addBoxes(m, &.{ ops.b5(0, -0.10, zc, hx, 0.26, hz + 0.12, s_conc_dark, s_conc_pad), ops.b5(-hx * 0.62, 0.52, 0.12, 0.32, 0.42, 0.34, s_tech, s_steel), ops.b5(-hx * 0.62, 0.62, 0.465, 0.025, 0.20, 0.012, if (is_red) s_beacon_red else s_beacon_blue, null) });
    const count: usize = if (width >= 3.4) 2 else 1;
    const pw = if (count == 2) std.math.clamp(width * 0.44, 1.35, 2.25) else std.math.clamp(width * 0.82, 1.45, 2.65);
    const ph = std.math.clamp(depth * 0.82 + 0.45, 1.05, 1.95);
    for (0..count) |i| try addSolarPanelUnit(m, v3(if (count == 2) (@as(f32, @floatFromInt(i)) - 0.5) * (pw + 0.28) else 0.0, 0.14, zc + 0.10), 0.0, pw, ph, 0.72, -0.44, false);
    ops.transformRange3D(m, vs, sim3(wall_pos, fy), yaw, 0.0, 0.0);
}

pub fn addRooftopSolarArray(m: *CadMesh, center_sim: Vec2, deck_y: f32, usable_r: f32, is_red: bool, seed: u32) !void {
    const rp = std.math.clamp(usable_r * 0.82, 2.1, 3.1);
    try ops.addCylinder(m, chunker.simToXZ(center_sim), deck_y - 0.45, deck_y + 0.16, rp, rp - 0.12, 8, 0.04, s_conc_dark, s_conc_pad);
    const vs = m.verts.items.len;
    const rows: usize = if (rp >= 2.55) 2 else 1;
    const pw = std.math.clamp(rp * 1.32, 2.4, 3.6);
    const ph = std.math.clamp(rp * 0.62, 1.35, 1.85);
    for (0..rows) |ri| try addSolarPanelUnit(m, v3(0, 0.14, if (rows == 2) (@as(f32, @floatFromInt(ri)) - 0.5) * (ph * 1.18) else 0.0), 0.0, pw, ph, 0.68 + @as(f32, @floatFromInt(ri)) * 0.14, 0.48, false);
    try ops.addBoxes(m, &.{ ops.b5(-pw * 0.5 - 0.34, 0.52, 0.0, 0.28, 0.38, 0.42, s_tech, s_steel), ops.b5(-pw * 0.5 - 0.34, 0.62, 0.425, 0.028, 0.20, 0.012, if (is_red) s_beacon_red else s_beacon_blue, null) });
    ops.transformRange3D(m, vs, sim3(center_sim, deck_y), sun_panel_yaw + (ops.hash1(center_sim.x * 0.17, center_sim.y * 0.23, seed) - 0.5) * 0.18, 0.0, 0.0);
}

pub fn addSolarFarmRow(m: *CadMesh, start_sim: Vec2, dir_sim: Vec2, count: usize, spacing: f32, cable_target_sim: Vec2, is_red: bool) !void {
    if (count == 0) return;
    const d = dir_sim.norm();
    var prev_bus: ?Vec3 = null;
    for (0..count) |i| {
        const ps = start_sim.add(d.mul(@as(f32, @floatFromInt(i)) * spacing));
        const fy = T.floor(ps);
        try addSolarPanelUnit(m, sim3(ps, fy), sun_panel_yaw, 3.45, 2.05, 1.05, 0.48, true);
        const bp = sim3(ps, fy + 0.14);
        if (prev_bus) |pb| try bm(m, pb, bp, 0.12, 0.10, s_dark_metal);
        prev_bus = bp;
    }
    const mid = start_sim.add(d.mul(@as(f32, @floatFromInt(count - 1)) * spacing * 0.5));
    const sub = mid.lerp(cable_target_sim, 0.38);
    try ops.xformBoxes(m, sub, T.floor(sub), std.math.atan2(cable_target_sim.y - mid.y, cable_target_sim.x - mid.x), &.{ ops.b5(0, 0.34, 0, 0.55, 0.48, 0.42, s_conc_dark, s_conc_pad), ops.b5(0, 0.46, 0.425, 0.04, 0.24, 0.015, if (is_red) s_beacon_red else s_beacon_blue, null) });
    try bm(m, sim3(mid, T.floor(mid) + 0.12), sim3(cable_target_sim, T.floor(cable_target_sim) + 0.12), 0.14, 0.10, s_cable);
}

pub fn addLunarRocket(m: *CadMesh, center_sim: Vec2, deck_y: f32, yaw: f32, lander_style: bool, is_red: bool) !void {
    const xz = chunker.simToXZ(center_sim);
    const beacon_s = if (is_red) s_beacon_red else s_beacon_blue;
    try ops.addCyls(m, xz, &.{ ops.cy(0, 0, deck_y - 0.65, deck_y + 0.28, 3.35, 3.10, 8, 0.06, s_conc_dark, s_conc_pad), ops.cy(0, 0, deck_y + 0.26, deck_y + 0.36, 2.25, 2.15, 8, 0.03, s_tech, s_dark_metal) });
    for (0..4) |bi| {
        const ang = yaw + @as(f32, @floatFromInt(bi)) * std.math.pi * 0.5 + 0.4;
        try bm(m, v3(xz.x + @cos(ang) * 1.45, deck_y + 0.34, xz.y + @sin(ang) * 1.45), v3(xz.x + @cos(ang) * 3.05, deck_y + 0.30, xz.y + @sin(ang) * 3.05), 0.26, 0.12, s_conc_pad);
    }
    const vs = m.verts.items.len;
    if (lander_style) {
        for (0..3) |li| {
            const ang = @as(f32, @floatFromInt(li)) * std.math.tau / 3.0 + 0.25;
            const ca = @cos(ang);
            const sa = @sin(ang);
            const knee = v3(ca * 1.95, 1.55, sa * 1.95);
            const foot = v3(ca * 2.72, 0.40, sa * 2.72);
            try bm(m, v3(ca * 0.68, 2.45, sa * 0.68), knee, 0.26, 0.20, s_aero_white);
            try bm(m, knee, foot, 0.20, 0.16, s_aero_white);
            try bm(m, v3(ca * 0.62, 1.38, sa * 0.62), knee, 0.10, 0.10, s_steel);
            try ops.addCylinder(m, Vec2.init(foot.x, foot.z), 0.26, 0.44, 0.38, 0.30, 8, 0.03, s_dark_metal, s_steel);
        }
        try ops.addCyls(m, Vec2.init(0, 0), &.{
            ops.cy(0, 0, 0.72, 1.35, 0.52, 0.28, 12, 0.03, s_dark_metal, s_tech),
            ops.cy(0, 0, 1.30, 1.72, 0.66, 0.76, 12, 0.04, s_kapton_gold, null),
            ops.cy(0, 0, 1.68, 5.45, 0.78, 0.72, 12, 0.05, s_aero_white, null),
            ops.cy(0, 0, 5.42, 5.78, 0.70, 0.68, 12, 0.02, s_tech, s_dark_metal),
            ops.cy(0, 0, 5.76, 6.65, 0.70, 0.32, 12, 0.04, s_aero_white, null),
        });
        try ops.addBox5(m, v3(0.75, 3.65, 0), v3(0.08, 1.75, 0.11), s_steel, s_steel);
        try ops.addCyls(m, Vec2.init(0, 0), &.{ ops.cy(0, 0, 6.60, 8.35, 0.055, 0.028, 6, 0.01, s_aero_frame, null), ops.cy(0, 0, 8.28, 8.55, 0.085, 0.065, 6, 0.01, beacon_s, null) });
    } else {
        for (0..4) |fi| {
            const ang = @as(f32, @floatFromInt(fi)) * std.math.pi * 0.5 + 0.4;
            const ca = @cos(ang);
            const sa = @sin(ang);
            try bm(m, v3(ca * 0.72, 2.05, sa * 0.72), v3(ca * 1.48, 0.42, sa * 1.48), 0.18, 0.36, s_dark_metal);
            try ops.addCylinder(m, Vec2.init(ca * 0.42, sa * 0.42), 0.32, 0.88, 0.24, 0.14, 8, 0.02, s_dark_metal, s_tech);
        }
        try ops.addCyls(m, Vec2.init(0, 0), &.{
            ops.cy(0, 0, 0.85, 1.25, 0.88, 0.86, 12, 0.04, s_kapton_gold, null),
            ops.cy(0, 0, 1.22, 4.35, 0.86, 0.82, 12, 0.04, s_aero_white, null),
            ops.cy(0, 0, 4.32, 4.92, 0.82, 0.76, 12, 0.03, s_dark_metal, s_tech),
            ops.cy(0, 0, 4.90, 6.75, 0.76, 0.70, 12, 0.04, s_aero_white, null),
            ops.cy(0, 0, 6.72, 8.15, 0.70, 0.14, 12, 0.04, s_aero_white, null),
            ops.cy(0, 0, 8.10, 8.95, 0.06, 0.03, 6, 0.01, s_aero_frame, null),
            ops.cy(0, 0, 8.88, 9.12, 0.08, 0.06, 6, 0.01, beacon_s, null),
        });
        const gx: f32 = 2.05;
        const gh: f32 = 7.15;
        const gw: f32 = 0.48;
        const coff = [4][2]f32{ .{ -gw, -gw }, .{ gw, -gw }, .{ gw, gw }, .{ -gw, gw } };
        for (coff) |co| try ops.addBeam(m, v3(gx + co[0], 0.30, co[1]), v3(gx + co[0], gh, co[1]), 0.10, 0.10, v3(0, 0, 1), s_steel);
        var gy: f32 = 1.45;
        while (gy <= gh) : (gy += 1.40) for (0..4) |ei| {
            const a = coff[ei];
            const b = coff[(ei + 1) % 4];
            try bm(m, v3(gx + a[0], gy, a[1]), v3(gx + b[0], gy, b[1]), 0.075, 0.075, s_steel);
            try bm(m, v3(gx + a[0], gy - 1.40, a[1]), v3(gx + b[0], gy, b[1]), 0.06, 0.06, s_dark_metal);
        };
        try bm(m, v3(gx - gw, 4.65, 0), v3(0.80, 4.65, 0), 0.16, 0.14, s_steel);
        try bm(m, v3(gx - gw, 6.20, 0), v3(0.74, 6.20, 0), 0.14, 0.12, s_steel);
        try ops.addBox5(m, v3(gx, gh + 0.14, 0), v3(0.14, 0.14, 0.14), beacon_s, beacon_s);
    }
    ops.transformRange3D(m, vs, sim3(center_sim, deck_y), yaw, 0.0, 0.0);
}

fn dPt(a: f32, r: f32, y: f32) Vec3 {
    return v3(@cos(a) * r, y, @sin(a) * r);
}

pub fn addDeepSpaceSatellite(m: *CadMesh, center_sim: Vec2, deck_y: f32, aim_yaw: f32, is_red: bool) !void {
    const beacon_s = if (is_red) s_beacon_red else s_beacon_blue;
    try ops.addCyls(m, chunker.simToXZ(center_sim), &.{ ops.cy(0, 0, deck_y - 0.65, deck_y + 0.28, 3.15, 2.95, 8, 0.06, s_conc_dark, s_conc_pad), ops.cy(0, 0, deck_y + 0.26, deck_y + 1.42, 1.52, 1.36, 8, 0.05, s_conc_pad, null), ops.cy(0, 0, deck_y + 1.40, deck_y + 1.92, 1.18, 1.06, 12, 0.04, s_dark_metal, s_steel) });
    const vs = m.verts.items.len;
    try ops.addBoxes(m, &.{ ops.b5(-2.05, 0.72, 0.35, 0.68, 0.52, 0.85, s_conc_dark, s_conc_pad), ops.b5(-2.05, 0.84, 1.21, 0.036, 0.28, 0.015, beacon_s, null) });
    try addSolarPanelUnit(m, v3(2.15, 0.26, -0.35), 0.35, 1.95, 1.25, 0.62, 0.45, false);
    for ([_]f32{ -0.78, 0.78 }) |sx| try ops.addBeam(m, v3(sx * 0.82, 1.80, 0), v3(sx, 3.18, 0), 0.24, 0.28, v3(0, 0, 1), s_steel);
    try bm(m, v3(-0.92, 3.15, 0), v3(0.92, 3.15, 0), 0.24, 0.24, s_dark_metal);
    const vs_dish = m.verts.items.len;
    try ops.addCylinder(m, Vec2.init(0, 0), -0.32, 0.22, 0.56, 0.44, 12, 0.03, s_dark_metal, s_kapton_gold);
    for (0..12) |k| {
        const a0 = @as(f32, @floatFromInt(k)) * std.math.tau / 12.0;
        const a1 = @as(f32, @floatFromInt((k + 1) % 12)) * std.math.tau / 12.0;
        try m.addQuad(dPt(a0, 0.44, 0.08), dPt(a1, 0.44, 0.08), dPt(a1, 1.42, 0.36), dPt(a0, 1.42, 0.36), s_aero_white);
        try m.addQuad(dPt(a0, 1.42, 0.36), dPt(a1, 1.42, 0.36), dPt(a1, 2.48, 1.04), dPt(a0, 2.48, 1.04), s_aero_white);
        try m.addQuad(dPt(a0, 0.44, -0.06), dPt(a0, 1.42, 0.22), dPt(a1, 1.42, 0.22), dPt(a1, 0.44, -0.06), s_dark_metal);
        try m.addQuad(dPt(a0, 1.42, 0.22), dPt(a0, 2.48, 0.90), dPt(a1, 2.48, 0.90), dPt(a1, 1.42, 0.22), s_dark_metal);
        try m.addQuad(dPt(a0, 2.48, 0.90), dPt(a0, 2.48, 1.04), dPt(a1, 2.48, 1.04), dPt(a1, 2.48, 0.90), s_aero_frame);
        if ((k & 1) == 0) try bm(m, dPt(a0, 0.44, 0.08 - 0.14 * 1.4), dPt(a0, 2.48, 1.04 - 0.14 * 1.2), 0.08, 0.14, s_steel);
    }
    for (0..3) |ti| {
        const ang = @as(f32, @floatFromInt(ti)) * std.math.tau / 3.0 + 0.3;
        try bm(m, dPt(ang, 1.77, 0.54), v3(0, 2.38, 0), 0.065, 0.065, s_steel);
    }
    try ops.addCyls(m, Vec2.init(0, 0), &.{ ops.cy(0, 0, 2.15, 2.58, 0.24, 0.16, 8, 0.03, s_dark_metal, s_aero_frame), ops.cy(0, 0, 2.56, 2.86, 0.10, 0.06, 6, 0.01, beacon_s, null) });
    ops.transformRange3D(m, vs_dish, v3(0, 3.24, 0), 0.0, 0.72, 0.0);
    ops.transformRange3D(m, vs, sim3(center_sim, deck_y), aim_yaw, 0.0, 0.0);
}
