const std = @import("std");
const math = @import("math");
const T = @import("../sim/terrain.zig");
const mesh_mod = @import("mesh.zig");
const ops = @import("ops.zig");
const chunker = @import("chunker.zig");
const sk = @import("../skeleton.zig");

const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;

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

pub fn addSolarPanelUnit(
    m: *CadMesh,
    world_base: Vec3,
    yaw: f32,
    panel_w: f32,
    panel_h: f32,
    pedestal_h: f32,
    tilt_rad: f32,
    with_pad: bool,
) !void {
    const vs_all = m.verts.items.len;

    if (with_pad) {
        try addBox5(m, Vec3.init(0, -0.14, 0), Vec3.init(panel_w * 0.34, 0.24, panel_h * 0.30), s_conc_dark, s_conc_pad);
    }
    try addBox5(m, Vec3.init(0, 0.14, 0), Vec3.init(0.24, 0.08, 0.24), s_dark_metal, s_steel);

    const col_h = @max(0.45, pedestal_h);
    try addBox5(m, Vec3.init(0, col_h * 0.5 + 0.10, 0), Vec3.init(0.11, col_h * 0.5, 0.11), s_steel, s_steel);
    try addBox5(m, Vec3.init(0, col_h + 0.06, 0), Vec3.init(0.16, 0.09, 0.16), s_kapton_gold, s_kapton_gold);
    try addBox5(m, Vec3.init(0, col_h + 0.15, 0), Vec3.init(panel_w * 0.36, 0.06, 0.07), s_dark_metal, s_steel);

    const vs_wing = m.verts.items.len;
    const hw = panel_w * 0.5;
    const hh = panel_h * 0.5;
    const thick: f32 = 0.045;
    const rim: f32 = 0.055;

    try m.addBox(Vec3.init(0, -thick * 0.5, 0), Vec3.init(hw, thick * 0.5, hh), s_dark_metal, s_steel);
    try addBox5(m, Vec3.init(0, thick * 0.45, hh - rim * 0.5), Vec3.init(hw, thick * 0.55, rim * 0.5), s_aero_frame, s_aero_frame);
    try addBox5(m, Vec3.init(0, thick * 0.45, -hh + rim * 0.5), Vec3.init(hw, thick * 0.55, rim * 0.5), s_aero_frame, s_aero_frame);
    try addBox5(m, Vec3.init(-hw + rim * 0.5, thick * 0.45, 0), Vec3.init(rim * 0.5, thick * 0.55, hh), s_aero_frame, s_aero_frame);
    try addBox5(m, Vec3.init(hw - rim * 0.5, thick * 0.45, 0), Vec3.init(rim * 0.5, thick * 0.55, hh), s_aero_frame, s_aero_frame);

    try addBox5(m, Vec3.init(0, thick * 0.28, 0), Vec3.init(hw - rim, thick * 0.32, hh - rim), s_solar_dark, s_solar_cell);

    const n_cols: usize = @max(2, @min(6, @as(usize, @intFromFloat(@round(panel_w / 0.58)))));
    for (1..n_cols) |ci| {
        const fx = (@as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(n_cols)) - 0.5) * (panel_w - rim * 2.0);
        try addBox5(m, Vec3.init(fx, thick * 0.58, 0), Vec3.init(0.022, 0.014, hh - rim), s_aero_frame, s_aero_frame);
    }
    const n_rows: usize = @max(2, @min(4, @as(usize, @intFromFloat(@round(panel_h / 0.62)))));
    for (1..n_rows) |ri| {
        const fz = (@as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(n_rows)) - 0.5) * (panel_h - rim * 2.0);
        try addBox5(m, Vec3.init(0, thick * 0.58, fz), Vec3.init(hw - rim, 0.014, 0.020), s_aero_frame, s_aero_frame);
    }
    try addBox5(m, Vec3.init(0, thick * 0.64, 0), Vec3.init(0.042, 0.022, hh - rim * 0.5), s_aero_frame, s_aero_frame);

    transformRange3D(m, vs_wing, Vec3.init(0, col_h + 0.22, 0), 0.0, tilt_rad, 0.0);
    transformRange3D(m, vs_all, world_base, yaw, 0.0, 0.0);
}

pub fn addWallSolarBay(
    m: *CadMesh,
    wall_pos: Vec2,
    fy: f32,
    yaw: f32,
    width: f32,
    depth: f32,
    is_red: bool,
) !void {
    const vs = m.verts.items.len;
    const hx = width * 0.5;
    const hz = depth * 0.5;
    const zc = hz - 0.12;
    const slot_s = if (is_red) s_beacon_red else s_beacon_blue;

    try addBox5(m, Vec3.init(0, -0.10, zc), Vec3.init(hx, 0.26, hz + 0.12), s_conc_dark, s_conc_pad);
    try addBox5(m, Vec3.init(-hx * 0.62, 0.52, 0.12), Vec3.init(0.32, 0.42, 0.34), s_tech, s_steel);
    try addBox5(m, Vec3.init(-hx * 0.62, 0.62, 0.465), Vec3.init(0.025, 0.20, 0.012), slot_s, slot_s);

    const count: usize = if (width >= 3.4) 2 else 1;
    const pw = if (count == 2) std.math.clamp(width * 0.44, 1.35, 2.25) else std.math.clamp(width * 0.82, 1.45, 2.65);
    const ph = std.math.clamp(depth * 0.82 + 0.45, 1.05, 1.95);
    for (0..count) |i| {
        const px = if (count == 2) (@as(f32, @floatFromInt(i)) - 0.5) * (pw + 0.28) else 0.0;
        try addSolarPanelUnit(m, Vec3.init(px, 0.14, zc + 0.10), 0.0, pw, ph, 0.72, -0.44, false);
    }

    transformRange3D(m, vs, chunker.simToWorld(wall_pos, fy), yaw, 0.0, 0.0);
}

pub fn addRooftopSolarArray(
    m: *CadMesh,
    center_sim: Vec2,
    deck_y: f32,
    usable_r: f32,
    is_red: bool,
    seed: u32,
) !void {
    const r_pad = std.math.clamp(usable_r * 0.82, 2.1, 3.1);
    const xz = chunker.simToXZ(center_sim);
    const slot_s = if (is_red) s_beacon_red else s_beacon_blue;

    try ops.addCylinder(m, xz, deck_y - 0.45, deck_y + 0.16, r_pad, r_pad - 0.12, 8, 0.04, s_conc_dark, s_conc_pad);

    const vs = m.verts.items.len;
    const rows: usize = if (r_pad >= 2.55) 2 else 1;
    const pw = std.math.clamp(r_pad * 1.32, 2.4, 3.6);
    const ph = std.math.clamp(r_pad * 0.62, 1.35, 1.85);
    const skew = (hash1(center_sim.x * 0.17, center_sim.y * 0.23, seed) - 0.5) * 0.18;

    for (0..rows) |ri| {
        const rz = if (rows == 2) (@as(f32, @floatFromInt(ri)) - 0.5) * (ph * 1.18) else 0.0;
        const ped_h = 0.68 + @as(f32, @floatFromInt(ri)) * 0.14;
        try addSolarPanelUnit(m, Vec3.init(0, 0.14, rz), 0.0, pw, ph, ped_h, 0.48, false);
    }
    try addBox5(m, Vec3.init(-pw * 0.5 - 0.34, 0.52, 0.0), Vec3.init(0.28, 0.38, 0.42), s_tech, s_steel);
    try addBox5(m, Vec3.init(-pw * 0.5 - 0.34, 0.62, 0.425), Vec3.init(0.028, 0.20, 0.012), slot_s, slot_s);

    transformRange3D(m, vs, chunker.simToWorld(center_sim, deck_y), sun_panel_yaw + skew, 0.0, 0.0);
}

pub fn addSolarFarmRow(
    m: *CadMesh,
    start_sim: Vec2,
    dir_sim: Vec2,
    count: usize,
    spacing: f32,
    cable_target_sim: Vec2,
    is_red: bool,
) !void {
    if (count == 0) return;
    const d = dir_sim.norm();
    const slot_s = if (is_red) s_beacon_red else s_beacon_blue;

    var prev_bus: ?Vec3 = null;
    for (0..count) |i| {
        const p_sim = start_sim.add(d.mul(@as(f32, @floatFromInt(i)) * spacing));
        const fy = T.floor(p_sim);
        try addSolarPanelUnit(m, chunker.simToWorld(p_sim, fy), sun_panel_yaw, 3.45, 2.05, 1.05, 0.48, true);

        const bus_pt = chunker.simToWorld(p_sim, fy + 0.14);
        if (prev_bus) |pb| {
            try ops.addBeam(m, pb, bus_pt, 0.12, 0.10, Vec3.init(0, 1, 0), s_dark_metal);
        }
        prev_bus = bus_pt;
    }

    const mid_sim = start_sim.add(d.mul(@as(f32, @floatFromInt(count - 1)) * spacing * 0.5));
    const mid_y = T.floor(mid_sim);
    const dst_y = T.floor(cable_target_sim);
    const vs_sub = m.verts.items.len;
    try addBox5(m, Vec3.init(0, 0.34, 0), Vec3.init(0.55, 0.48, 0.42), s_conc_dark, s_conc_pad);
    try addBox5(m, Vec3.init(0, 0.46, 0.425), Vec3.init(0.04, 0.24, 0.015), slot_s, slot_s);
    const sub_pos = mid_sim.lerp(cable_target_sim, 0.38);
    transformRange3D(m, vs_sub, chunker.simToWorld(sub_pos, T.floor(sub_pos)), std.math.atan2(cable_target_sim.y - mid_sim.y, cable_target_sim.x - mid_sim.x), 0.0, 0.0);
    try ops.addBeam(m, chunker.simToWorld(mid_sim, mid_y + 0.12), chunker.simToWorld(cable_target_sim, dst_y + 0.12), 0.14, 0.10, Vec3.init(0, 1, 0), s_cable);
}

pub fn addLunarRocket(
    m: *CadMesh,
    center_sim: Vec2,
    deck_y: f32,
    yaw: f32,
    lander_style: bool,
    is_red: bool,
) !void {
    const xz = chunker.simToXZ(center_sim);
    const beacon_s = if (is_red) s_beacon_red else s_beacon_blue;

    try ops.addCylinder(m, xz, deck_y - 0.65, deck_y + 0.28, 3.35, 3.10, 8, 0.06, s_conc_dark, s_conc_pad);
    try ops.addCylinder(m, xz, deck_y + 0.26, deck_y + 0.36, 2.25, 2.15, 8, 0.03, s_tech, s_dark_metal);
    for (0..4) |bi| {
        const ang = yaw + @as(f32, @floatFromInt(bi)) * std.math.pi * 0.5 + 0.4;
        const p0 = Vec3.init(xz.x + @cos(ang) * 1.45, deck_y + 0.34, xz.y + @sin(ang) * 1.45);
        const p1 = Vec3.init(xz.x + @cos(ang) * 3.05, deck_y + 0.30, xz.y + @sin(ang) * 3.05);
        try ops.addBeam(m, p0, p1, 0.26, 0.12, Vec3.init(0, 1, 0), s_conc_pad);
    }

    const vs = m.verts.items.len;
    if (lander_style) {
        for (0..3) |li| {
            const ang = @as(f32, @floatFromInt(li)) * std.math.tau / 3.0 + 0.25;
            const ca = @cos(ang);
            const sa = @sin(ang);
            const hip = Vec3.init(ca * 0.68, 2.45, sa * 0.68);
            const knee = Vec3.init(ca * 1.95, 1.55, sa * 1.95);
            const foot = Vec3.init(ca * 2.72, 0.40, sa * 2.72);
            try ops.addBeam(m, hip, knee, 0.26, 0.20, Vec3.init(0, 1, 0), s_aero_white);
            try ops.addBeam(m, knee, foot, 0.20, 0.16, Vec3.init(0, 1, 0), s_aero_white);
            try ops.addBeam(m, Vec3.init(ca * 0.62, 1.38, sa * 0.62), knee, 0.10, 0.10, Vec3.init(0, 1, 0), s_steel);
            try ops.addCylinder(m, Vec2.init(foot.x, foot.z), 0.26, 0.44, 0.38, 0.30, 8, 0.03, s_dark_metal, s_steel);
        }

        try ops.addCylinder(m, Vec2.init(0, 0), 0.72, 1.35, 0.52, 0.28, 12, 0.03, s_dark_metal, s_tech);
        try ops.addCylinder(m, Vec2.init(0, 0), 1.30, 1.72, 0.66, 0.76, 12, 0.04, s_kapton_gold, s_kapton_gold);

        try ops.addCylinder(m, Vec2.init(0, 0), 1.68, 5.45, 0.78, 0.72, 12, 0.05, s_aero_white, s_aero_white);
        try ops.addCylinder(m, Vec2.init(0, 0), 5.42, 5.78, 0.70, 0.68, 12, 0.02, s_tech, s_dark_metal);
        try ops.addCylinder(m, Vec2.init(0, 0), 5.76, 6.65, 0.70, 0.32, 12, 0.04, s_aero_white, s_aero_white);
        try addBox5(m, Vec3.init(0.75, 3.65, 0), Vec3.init(0.08, 1.75, 0.11), s_steel, s_steel);
        try ops.addCylinder(m, Vec2.init(0, 0), 6.60, 8.35, 0.055, 0.028, 6, 0.01, s_aero_frame, s_aero_frame);
        try ops.addCylinder(m, Vec2.init(0, 0), 8.28, 8.55, 0.085, 0.065, 6, 0.01, beacon_s, beacon_s);
    } else {
        for (0..4) |fi| {
            const ang = @as(f32, @floatFromInt(fi)) * std.math.pi * 0.5 + 0.4;
            const ca = @cos(ang);
            const sa = @sin(ang);
            try ops.addBeam(m, Vec3.init(ca * 0.72, 2.05, sa * 0.72), Vec3.init(ca * 1.48, 0.42, sa * 1.48), 0.18, 0.36, Vec3.init(0, 1, 0), s_dark_metal);
            try ops.addCylinder(m, Vec2.init(ca * 0.42, sa * 0.42), 0.32, 0.88, 0.24, 0.14, 8, 0.02, s_dark_metal, s_tech);
        }
        try ops.addCylinder(m, Vec2.init(0, 0), 0.85, 1.25, 0.88, 0.86, 12, 0.04, s_kapton_gold, s_kapton_gold);
        try ops.addCylinder(m, Vec2.init(0, 0), 1.22, 4.35, 0.86, 0.82, 12, 0.04, s_aero_white, s_aero_white);
        try ops.addCylinder(m, Vec2.init(0, 0), 4.32, 4.92, 0.82, 0.76, 12, 0.03, s_dark_metal, s_tech);
        try ops.addCylinder(m, Vec2.init(0, 0), 4.90, 6.75, 0.76, 0.70, 12, 0.04, s_aero_white, s_aero_white);
        try ops.addCylinder(m, Vec2.init(0, 0), 6.72, 8.15, 0.70, 0.14, 12, 0.04, s_aero_white, s_aero_white);
        try ops.addCylinder(m, Vec2.init(0, 0), 8.10, 8.95, 0.06, 0.03, 6, 0.01, s_aero_frame, s_aero_frame);
        try ops.addCylinder(m, Vec2.init(0, 0), 8.88, 9.12, 0.08, 0.06, 6, 0.01, beacon_s, beacon_s);

        const gx: f32 = 2.05;
        const gz: f32 = 0.0;
        const gh: f32 = 7.15;
        const gw: f32 = 0.48;
        const c_off = [4][2]f32{ .{ -gw, -gw }, .{ gw, -gw }, .{ gw, gw }, .{ -gw, gw } };
        for (c_off) |co| {
            try ops.addBeam(m, Vec3.init(gx + co[0], 0.30, gz + co[1]), Vec3.init(gx + co[0], gh, gz + co[1]), 0.10, 0.10, Vec3.init(0, 0, 1), s_steel);
        }
        var gy: f32 = 1.45;
        while (gy <= gh) : (gy += 1.40) {
            for (0..4) |ei| {
                const a = c_off[ei];
                const b = c_off[(ei + 1) % 4];
                try ops.addBeam(m, Vec3.init(gx + a[0], gy, gz + a[1]), Vec3.init(gx + b[0], gy, gz + b[1]), 0.075, 0.075, Vec3.init(0, 1, 0), s_steel);
                try ops.addBeam(m, Vec3.init(gx + a[0], gy - 1.40, gz + a[1]), Vec3.init(gx + b[0], gy, gz + b[1]), 0.06, 0.06, Vec3.init(0, 1, 0), s_dark_metal);
            }
        }
        try ops.addBeam(m, Vec3.init(gx - gw, 4.65, 0), Vec3.init(0.80, 4.65, 0), 0.16, 0.14, Vec3.init(0, 1, 0), s_steel);
        try ops.addBeam(m, Vec3.init(gx - gw, 6.20, 0), Vec3.init(0.74, 6.20, 0), 0.14, 0.12, Vec3.init(0, 1, 0), s_steel);
        try addBox5(m, Vec3.init(gx, gh + 0.14, gz), Vec3.init(0.14, 0.14, 0.14), beacon_s, beacon_s);
    }

    transformRange3D(m, vs, chunker.simToWorld(center_sim, deck_y), yaw, 0.0, 0.0);
}

pub fn addDeepSpaceSatellite(
    m: *CadMesh,
    center_sim: Vec2,
    deck_y: f32,
    aim_yaw: f32,
    is_red: bool,
) !void {
    const xz = chunker.simToXZ(center_sim);
    const beacon_s = if (is_red) s_beacon_red else s_beacon_blue;

    try ops.addCylinder(m, xz, deck_y - 0.65, deck_y + 0.28, 3.15, 2.95, 8, 0.06, s_conc_dark, s_conc_pad);
    try ops.addCylinder(m, xz, deck_y + 0.26, deck_y + 1.42, 1.52, 1.36, 8, 0.05, s_conc_pad, s_conc_pad);
    try ops.addCylinder(m, xz, deck_y + 1.40, deck_y + 1.92, 1.18, 1.06, 12, 0.04, s_dark_metal, s_steel);

    const vs = m.verts.items.len;
    try addBox5(m, Vec3.init(-2.05, 0.72, 0.35), Vec3.init(0.68, 0.52, 0.85), s_conc_dark, s_conc_pad);
    try addBox5(m, Vec3.init(-2.05, 0.84, 1.21), Vec3.init(0.036, 0.28, 0.015), beacon_s, beacon_s);
    try addSolarPanelUnit(m, Vec3.init(2.15, 0.26, -0.35), 0.35, 1.95, 1.25, 0.62, 0.45, false);

    for ([_]f32{ -0.78, 0.78 }) |sx| {
        try ops.addBeam(m, Vec3.init(sx * 0.82, 1.80, 0), Vec3.init(sx, 3.18, 0), 0.24, 0.28, Vec3.init(0, 0, 1), s_steel);
    }
    try ops.addBeam(m, Vec3.init(-0.92, 3.15, 0), Vec3.init(0.92, 3.15, 0), 0.24, 0.24, Vec3.init(0, 1, 0), s_dark_metal);

    const vs_dish = m.verts.items.len;
    const dish_segs: usize = 12;
    const r_hub: f32 = 0.44;
    const r_mid: f32 = 1.42;
    const r_rim: f32 = 2.48;
    const y_hub: f32 = 0.08;
    const y_mid: f32 = 0.36;
    const y_rim: f32 = 1.04;
    const back_t: f32 = 0.14;

    try ops.addCylinder(m, Vec2.init(0, 0), -0.32, y_hub + 0.14, r_hub + 0.12, r_hub, 12, 0.03, s_dark_metal, s_kapton_gold);

    for (0..dish_segs) |k| {
        const a0 = @as(f32, @floatFromInt(k)) * std.math.tau / @as(f32, @floatFromInt(dish_segs));
        const a1 = @as(f32, @floatFromInt((k + 1) % dish_segs)) * std.math.tau / @as(f32, @floatFromInt(dish_segs));
        const c0 = @cos(a0);
        const s0 = @sin(a0);
        const c1 = @cos(a1);
        const s1 = @sin(a1);

        const h0 = Vec3.init(c0 * r_hub, y_hub, s0 * r_hub);
        const h1 = Vec3.init(c1 * r_hub, y_hub, s1 * r_hub);
        const m0 = Vec3.init(c0 * r_mid, y_mid, s0 * r_mid);
        const m1 = Vec3.init(c1 * r_mid, y_mid, s1 * r_mid);
        const o0 = Vec3.init(c0 * r_rim, y_rim, s0 * r_rim);
        const o1 = Vec3.init(c1 * r_rim, y_rim, s1 * r_rim);

        try m.addQuad(h0, h1, m1, m0, s_aero_white);
        try m.addQuad(m0, m1, o1, o0, s_aero_white);

        const bh0 = Vec3.init(c0 * r_hub, y_hub - back_t, s0 * r_hub);
        const bh1 = Vec3.init(c1 * r_hub, y_hub - back_t, s1 * r_hub);
        const bm0 = Vec3.init(c0 * r_mid, y_mid - back_t, s0 * r_mid);
        const bm1 = Vec3.init(c1 * r_mid, y_mid - back_t, s1 * r_mid);
        const bo0 = Vec3.init(c0 * r_rim, y_rim - back_t, s0 * r_rim);
        const bo1 = Vec3.init(c1 * r_rim, y_rim - back_t, s1 * r_rim);
        try m.addQuad(bh0, bm0, bm1, bh1, s_dark_metal);
        try m.addQuad(bm0, bo0, bo1, bm1, s_dark_metal);
        try m.addQuad(bo0, o0, o1, bo1, s_aero_frame);

        if ((k & 1) == 0) {
            try ops.addBeam(m, Vec3.init(c0 * r_hub, y_hub - back_t * 1.4, s0 * r_hub), Vec3.init(c0 * r_rim, y_rim - back_t * 1.2, s0 * r_rim), 0.08, 0.14, Vec3.init(0, 1, 0), s_steel);
        }
    }

    const focus_pt = Vec3.init(0, 2.38, 0);
    for (0..3) |ti| {
        const ang = @as(f32, @floatFromInt(ti)) * std.math.tau / 3.0 + 0.3;
        const base_p = Vec3.init(@cos(ang) * (r_mid + 0.35), y_mid + 0.18, @sin(ang) * (r_mid + 0.35));
        try ops.addBeam(m, base_p, focus_pt, 0.065, 0.065, Vec3.init(0, 1, 0), s_steel);
    }
    try ops.addCylinder(m, Vec2.init(0, 0), 2.15, 2.58, 0.24, 0.16, 8, 0.03, s_dark_metal, s_aero_frame);
    try ops.addCylinder(m, Vec2.init(0, 0), 2.56, 2.86, 0.10, 0.06, 6, 0.01, beacon_s, beacon_s);

    transformRange3D(m, vs_dish, Vec3.init(0, 3.24, 0), 0.0, 0.72, 0.0);
    transformRange3D(m, vs, chunker.simToWorld(center_sim, deck_y), aim_yaw, 0.0, 0.0);
}

fn addBox5(m: *CadMesh, center: Vec3, half: Vec3, side: Surf, top: Surf) !void {
    const x0 = center.x - half.x;
    const x1 = center.x + half.x;
    const y0 = center.y - half.y;
    const y1 = center.y + half.y;
    const z0 = center.z - half.z;
    const z1 = center.z + half.z;
    const p000 = Vec3.init(x0, y0, z0);
    const p100 = Vec3.init(x1, y0, z0);
    const p110 = Vec3.init(x1, y1, z0);
    const p010 = Vec3.init(x0, y1, z0);
    const p001 = Vec3.init(x0, y0, z1);
    const p101 = Vec3.init(x1, y0, z1);
    const p111 = Vec3.init(x1, y1, z1);
    const p011 = Vec3.init(x0, y1, z1);
    try m.addQuad(p001, p101, p111, p011, side);
    try m.addQuad(p100, p000, p010, p110, side);
    try m.addQuad(p101, p100, p110, p111, side);
    try m.addQuad(p000, p001, p011, p010, side);
    try m.addQuad(p011, p111, p110, p010, top);
}

fn transformRange3D(m: *CadMesh, start_v: usize, offset: Vec3, yaw: f32, pitch: f32, roll: f32) void {
    const cy = @cos(yaw);
    const sy = @sin(yaw);
    const cp = @cos(pitch);
    const sp = @sin(pitch);
    const cr = @cos(roll);
    const sr = @sin(roll);

    const rot = struct {
        fn apply(v: [3]f32, cy_: f32, sy_: f32, cp_: f32, sp_: f32, cr_: f32, sr_: f32) [3]f32 {
            const x1 = v[0] * cr_ - v[1] * sr_;
            const y1 = v[0] * sr_ + v[1] * cr_;
            const z1 = v[2];
            const x2 = x1;
            const y2 = y1 * cp_ + z1 * sp_;
            const z2 = -y1 * sp_ + z1 * cp_;
            return .{ x2 * cy_ + z2 * sy_, y2, -x2 * sy_ + z2 * cy_ };
        }
    }.apply;

    for (m.verts.items[start_v..]) |*vt| {
        const rp = rot(vt.p, cy, sy, cp, sp, cr, sr);
        vt.p = .{ rp[0] + offset.x, rp[1] + offset.y, rp[2] + offset.z };
        const rn = rot(sk.unpackNormal(vt.n), cy, sy, cp, sp, cr, sr);
        vt.n = sk.packNormal(rn[0], rn[1], rn[2]);
        if (vt.tan[3] != 0) {
            const tv = [3]f32{
                @as(f32, @floatFromInt(vt.tan[0])) / 127.0,
                @as(f32, @floatFromInt(vt.tan[1])) / 127.0,
                @as(f32, @floatFromInt(vt.tan[2])) / 127.0,
            };
            const sg = @as(f32, @floatFromInt(vt.tan[3])) / 127.0;
            const rt = rot(tv, cy, sy, cp, sp, cr, sr);
            vt.tan = sk.packTangent(rt[0], rt[1], rt[2], sg);
        }
    }
}

fn hash1(x: f32, y: f32, seed: u32) f32 {
    const s = @sin(x * 127.1 + y * 311.7 + @as(f32, @floatFromInt(seed)) * 17.3) * 43758.547;
    return s - @floor(s);
}
