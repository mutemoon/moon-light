const std = @import("std");
const math = @import("math");
const T = @import("../sim/terrain.zig");
const params = @import("params.zig");
const mesh_mod = @import("mesh.zig");
const ops = @import("ops.zig");
const chunker = @import("chunker.zig");
const aerospace = @import("aerospace.zig");

const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;
const v3 = ops.v3;
const sim3 = ops.simP3;
const bm = ops.bm;
const srf = mesh_mod.sf;

const s_conc_b = srf(.clay, .concrete_panel, 2.6, 0.96);
const s_conc_top = srf(.clay, .concrete_panel, 5.5, 1.00);
const s_ruin = srf(.clay, .ruin_concrete, 2.2, 0.90);
const s_flute_b = srf(.wood, .fluted_steel, 1.5, 0.90);
const s_tech_b = srf(.lacquer, .tech_panel, 1.6, 0.86);
const s_steel = srf(.hemp, .structural_steel, 1.2, 0.92);
const s_pipe = srf(.hemp, .industrial_pipe, 1.4, 0.90);
const s_conc_o = srf(.clay, .concrete_panel, 2.6, 0.97);
const s_curb = srf(.clay, .concrete_curb, 2.4, 1.00);
const s_dark = srf(.stone, .ruin_concrete, 2.0, 0.62);
const s_flute_o = srf(.wood, .fluted_steel, 1.4, 0.88);
const s_steel_o = srf(.hemp, .structural_steel, 1.4, 0.90);
const s_cable = srf(.soot, null, 1.0, 0.85);
const s_tech_o = srf(.lacquer, .tech_panel, 1.4, 0.82);
const s_pit_dark = srf(.lacquer, null, 1.0, 0.50);
const s_lamp = srf(.lamp, null, 1.0, 1.0);
const s_tech_p = srf(.lacquer, .tech_panel, 1.4, 0.88);
const s_conc_p = srf(.clay, .concrete_curb, 1.8, 0.96);
const s_ruin_p = srf(.clay, .ruin_concrete, 2.0, 0.90);
const s_glass = srf(.porcelain, .glass_cove, 1.0, 0.96);
const s_rust = srf(.rust, .structural_steel, 1.2, 0.92);
const s_lumen = srf(.lumen, null, 1.0, 1.0);
const s_beacon = srf(.ms_crimson, null, 1.0, 1.0);

pub const dragon_pit = Vec2{ .x = 98.0, .y = 48.0 };
pub const baron_pit = Vec2{ .x = 48.0, .y = 98.0 };

pub fn buildAll(m: *CadMesh, cfg: params.MapArch) !void {
    try buildBastions(m, cfg);
    if (cfg.overpass_enable) try buildCornerOverpasses(m, cfg);
    try buildLunarSolarFarms(m);
    try buildObjectivePits(m, cfg);
}

fn buildBastions(m: *CadMesh, cfg: params.MapArch) !void {
    const r = @min(cfg.bastion_r, 3.05) * 0.96;
    const h = @max(cfg.bastion_h, 6.20);
    for ([4][4]f32{ .{ -4.5, 47.0, -1, 0 }, .{ 47.0, -4.5, 0, -1 }, .{ 101.0, 152.5, 0, 1 }, .{ 152.5, 101.0, 1, 0 } }, 0..) |b, idx| {
        const bp = Vec2{ .x = b[0], .y = b[1] };
        const by = T.floor(bp);
        const xz = chunker.simToXZ(bp);
        const light_s = if (idx < 2) s_lumen else s_beacon;
        try ops.addCyls(m, xz, &.{
            ops.cy(0, 0, by - 1.55, by + 0.82, r * 1.36, r * 1.22, 8, 0.16, s_conc_b, s_conc_top),
            ops.cy(0, 0, by + 0.78, by + 1.34, r * 1.16, r * 1.10, 16, 0.12, s_conc_b, s_conc_top),
            ops.cy(0, 0, by + 1.26, by + h * 0.50, r * 1.05, r * 0.96, 20, 0.14, s_conc_b, s_conc_top),
            ops.cy(0, 0, by + h * 0.48, by + h * 0.78, r * 0.85, r * 0.83, 20, 0.08, s_flute_b, s_tech_b),
            ops.cy(0, 0, by + h * 0.76, by + h, r * 0.96, r * 0.92, 20, 0.14, s_conc_b, s_conc_top),
        });
        try ops.addArcRing(m, xz, r * 0.81, r * 0.87, 0, std.math.tau, by + h * 0.60, by + h * 0.74, 20, s_tech_b, s_tech_b);
        for (0..8) |vi| {
            const va = @as(f32, @floatFromInt(vi)) * std.math.tau / 8.0;
            try ops.addArcRing(m, xz, r * 0.86, r * 0.90, va - 0.18, va + 0.18, by + h * 0.66, by + h * 0.70, 3, light_s, light_s);
            const ve = m.verts.items.len;
            try ops.addBoxes(m, &.{ ops.bx(r * 0.90, by + h * 0.74, 0, 0.20, 0.075, 0.48, s_conc_top, null, 0.02), ops.bx(r * 0.89, by + h * 0.60, 0, 0.18, 0.065, 0.44, s_steel, null, 0.02) });
            m.transformRange(ve, v3(xz.x, 0, xz.y), -va);
            const ang = va + std.math.pi / 8.0;
            const vs = m.verts.items.len;
            try ops.addBoxes(m, &.{ ops.bx(r * 0.96, by + h * 0.45, 0, 0.44, h * 0.45, 0.24, s_conc_b, s_conc_top, 0.05), ops.bx(r * 1.22, by + h * 0.21, 0, 0.26, h * 0.21, 0.20, s_conc_b, s_conc_top, 0.04), ops.bx(r * 0.98, by + h * 0.89, 0, 0.46, 0.08, 0.27, s_steel, null, 0.02) });
            try bm(m, v3(r * 1.24, by + h * 0.38, 0), v3(r * 0.82, by + h * 0.78, 0), 0.14, 0.14, s_steel);
            try bm(m, v3(r * 1.24, by + h * 0.74, 0), v3(r * 0.86, by + h * 0.40, 0), 0.11, 0.11, s_steel);
            m.transformRange(vs, v3(xz.x, 0, xz.y), -ang);
        }
        try ops.addArcRing(m, xz, r * 0.74, r * 0.93, 0, std.math.tau, by + h - 0.04, by + h + 0.34, 20, s_conc_b, s_conc_top);
        for (0..8) |ci| {
            const ca0 = @as(f32, @floatFromInt(ci)) * std.math.tau / 8.0 + 0.10;
            try ops.addArcRing(m, xz, r * 0.76, r * 0.93, ca0, ca0 + (std.math.tau / 8.0 - 0.20), by + h + 0.32, by + h + 0.72, 3, s_conc_b, s_conc_top);
        }
        try ops.addCyls(m, xz, &.{
            ops.cy(0, 0, by + h - 0.04, by + h + 0.68, r * 0.54, r * 0.48, 16, 0.08, s_tech_b, s_conc_top),
            ops.cy(-0.36, 0.30, by + h + 0.64, by + h + 1.04, 0.72, 0.48, 12, 0.09, s_conc_top, null),
            ops.cy(-0.36, 0.30, by + h + 1.00, by + h + 1.18, 0.44, 0.24, 12, 0.05, s_steel, null),
            ops.cy(0.52, 0.40, by + h + 0.64, by + h + 0.92, 0.40, 0.26, 10, 0.05, s_steel, s_conc_top),
        });
        const mb = v3(xz.x + 0.48, by + h + 0.64, xz.y - 0.44);
        try ops.addBeam(m, mb, mb.add(v3(0, 1.95, 0)), 0.10, 0.10, v3(1, 0, 0), s_steel);
        try bm(m, mb.add(v3(-0.42, 1.55, 0)), mb.add(v3(0.42, 1.55, 0)), 0.055, 0.055, s_steel);
        const vd = m.verts.items.len;
        try m.addBoxBeveled(v3(0, 0, 0), v3(0.42, 0.26, 0.065), 0.02, s_conc_top, s_steel);
        m.transformRange(vd, mb.add(v3(0, 1.18, 0)), @as(f32, @floatFromInt(idx)) * 1.57 + 0.6);
        for ([_]f32{ 0.0, 2.094, 4.188 }) |pa| {
            const dx = @cos(pa + 0.38);
            const dz = @sin(pa + 0.38);
            try ops.addPipe(m, &.{ v3(xz.x + dx * (r * 1.22), by + 0.62, xz.y + dz * (r * 1.22)), v3(xz.x + dx * (r * 1.08), by + h * 0.42, xz.y + dz * (r * 1.08)), v3(xz.x + dx * (r * 0.94), by + h * 0.72, xz.y + dz * (r * 0.94)), v3(xz.x + dx * (r * 0.78), by + h * 0.80, xz.y + dz * (r * 0.78)) }, 0.13, 6, 1, s_pipe);
        }
        try addRubblePile(m, .{ .x = b[0] + b[2] * (r * 1.55), .y = b[1] + b[3] * (r * 1.55) }, null, 2.4, 0.30, 5, cfg.seed + @as(u32, @intCast(idx)) * 37 + 11, s_ruin);
    }
}

fn buildCornerOverpasses(m: *CadMesh, cfg: params.MapArch) !void {
    for ([2]struct { p: Vec2, seed: u32 }{ .{ .p = .{ .x = 13.5, .y = 134.5 }, .seed = cfg.seed + 101 }, .{ .p = .{ .x = 134.5, .y = 13.5 }, .seed = cfg.seed + 211 } }) |g| {
        const v_start = m.verts.items.len;
        for ([_]f32{ -6.75, 6.75 }) |ax| try ops.addBoxes(m, &.{
            ops.bx(ax, 0.08, 0, 1.48, 0.82, 2.52, s_curb, null, 0.07),
            ops.bx(ax, 2.26, 0, 1.20, 2.08, 2.24, s_conc_o, s_curb, 0.07),
            ops.bx(ax, 4.30, 0, 1.06, 0.18, 2.08, s_flute_o, s_tech_o, 0.04),
            ops.bx(ax + (if (ax > 0) @as(f32, 1.16) else -1.16), 2.34, 0.22, 0.14, 0.42, 0.92, s_tech_o, null, 0),
        });
        try ops.addBoxes(m, &.{
            ops.bx(0, 4.92, 0, 8.46, 0.26, 2.52, s_conc_o, null, 0.05),
            ops.bx(0, 5.23, -2.42, 8.42, 0.075, 0.11, s_curb, null, 0.025),
            ops.bx(0, 5.23, 2.42, 8.42, 0.075, 0.11, s_curb, null, 0.025),
            ops.bx(0, 5.182, 0, 0.035, 0.008, 2.26, s_curb, null, 0),
            ops.bx(0, 4.58, 0, 8.26, 0.09, 2.32, s_tech_o, null, 0),
            ops.bx(0, 4.62, -2.43, 8.38, 0.048, 0.055, s_lamp, null, 0),
            ops.bx(0, 4.62, 2.43, 8.38, 0.048, 0.055, s_lamp, null, 0),
            ops.bx(-8.38, 4.62, 0, 0.055, 0.048, 2.43, s_lamp, null, 0),
            ops.bx(8.38, 4.62, 0, 0.055, 0.048, 2.43, s_lamp, null, 0),
            ops.bx(0, 4.38, -1.36, 6.15, 0.14, 0.24, s_flute_o, s_steel_o, 0.025),
            ops.bx(0, 4.38, 1.36, 6.15, 0.14, 0.24, s_flute_o, s_steel_o, 0.025),
        });
        for ([_]f32{ -1.0, 1.0 }) |sx| {
            const sseed = g.seed + @as(u32, if (sx > 0) 17 else 43);
            try ops.addBoxes(m, &.{
                ops.bx(sx * 10.15, -0.26, 0.08, 1.52, 0.26, 1.88, s_pit_dark, null, 0),
                ops.bx(sx * 10.15, 0.26, -1.68, 1.75, 0.72, 0.28, s_dark, s_ruin, 0.04),
                ops.bx(sx * 10.15, 0.12, 1.72, 1.68, 0.56, 0.26, s_dark, s_ruin, 0.04),
                ops.bx(sx * 8.62, 0.34, 0.06, 0.30, 0.82, 1.62, s_dark, null, 0.04),
                ops.bx(sx * 11.68, 0.30, 0.04, 0.32, 0.78, 1.56, s_dark, null, 0.04),
                ops.bx(sx * 8.42, 1.52, 0.12, 0.70, 1.84, 1.58, s_ruin, s_curb, 0.06),
                ops.bx(sx * 9.02, 0.96, -0.44, 0.44, 1.26, 0.76, s_ruin, s_dark, 0.05),
                ops.bx(sx * 12.12, 1.38, -0.04, 1.02, 1.72, 1.54, s_ruin, s_curb, 0.06),
                ops.bx(sx * 11.18, 0.84, 0.48, 0.50, 1.14, 0.72, s_ruin, s_dark, 0.05),
            });
            try ops.addWeldedRebarGrid(m, .{ .origin = v3(sx * 9.00, 2.38, 0.16), .out_dir = v3(sx, 0, 0), .span_dir = v3(0, 0, 1), .reach = 1.68, .height = 1.40, .layer_offset = 0.76, .n_horiz = 6, .n_vert = 4, .n_ties = 3, .rod_r = 0.028, .use_beam = true, .overpass = true, .seed = sseed, .surf_a = s_steel_o, .surf_b = s_steel_o });
            try ops.addWeldedRebarGrid(m, .{ .origin = v3(sx * 11.20, 2.15, -0.06), .out_dir = v3(-sx, 0, 0), .span_dir = v3(0, 0, 1), .reach = 1.48, .height = 1.24, .layer_offset = 0.72, .n_horiz = 6, .n_vert = 4, .n_ties = 3, .rod_r = 0.028, .use_beam = true, .overpass = true, .seed = sseed + 29, .surf_a = s_steel_o, .surf_b = s_steel_o });
            for (0..5) |ci| {
                const fc = @as(f32, @floatFromInt(ci)) - 2.0;
                try ops.addCable(m, v3(sx * 7.82, 2.44 + fc * 0.09, 0.32 + fc * 0.24), v3(sx * 11.72, 1.98 - fc * 0.08, 0.16 + fc * 0.22), 1.05 + @abs(fc) * 0.20, 0.050, 8, s_cable);
            }
            try ops.addCable(m, v3(sx * 8.15, 2.05, 1.25), v3(sx * 9.95, -0.14, 2.65), 0.42, 0.048, 6, s_cable);
            try ops.addCable(m, v3(sx * 8.20, 1.78, 0.92), v3(sx * 10.45, -0.16, 2.35), 0.36, 0.046, 6, s_cable);
            for ([5][7]f32{
                .{ sx * 9.78, 0.01, 0.78, 0.76, 0.13, 0.56, 0.32 * sx },
                .{ sx * 10.68, -0.02, -0.62, 0.68, 0.12, 0.52, -0.45 * sx },
                .{ sx * 10.05, -0.01, 2.15, 0.74, 0.12, 0.48, 0.74 * sx },
                .{ sx * 9.18, -0.02, -1.95, 0.62, 0.11, 0.44, -0.58 * sx },
                .{ sx * 11.15, -0.03, 2.55, 0.54, 0.10, 0.40, 0.22 * sx },
            }) |sl| {
                const vsl = m.verts.items.len;
                try m.addBoxBeveled(v3(0, 0, 0), v3(sl[3], sl[4], sl[5]), 0.025, s_ruin, s_curb);
                m.transformRange(vsl, v3(sl[0], sl[1], sl[2]), sl[6]);
            }
        }
        ops.xformSim(m, v_start, g.p, T.floor(g.p), std.math.pi * 0.25);
    }
}

fn buildLunarSolarFarms(m: *CadMesh) !void {
    for ([4]struct { s: Vec2, d: Vec2, dst: Vec2, red: bool }{
        .{ .s = .{ .x = 53.0, .y = -5.2 }, .d = .{ .x = 1.0, .y = 0.0 }, .dst = .{ .x = 57.5, .y = 4.6 }, .red = false },
        .{ .s = .{ .x = -5.2, .y = 53.5 }, .d = .{ .x = 0.0, .y = 1.0 }, .dst = .{ .x = 4.6, .y = 58.0 }, .red = false },
        .{ .s = .{ .x = 87.5, .y = 153.2 }, .d = .{ .x = 1.0, .y = 0.0 }, .dst = .{ .x = 92.0, .y = 143.5 }, .red = true },
        .{ .s = .{ .x = 153.2, .y = 85.5 }, .d = .{ .x = 0.0, .y = 1.0 }, .dst = .{ .x = 143.5, .y = 90.0 }, .red = true },
    }) |r| try aerospace.addSolarFarmRow(m, r.s, r.d, 3, 4.5, r.dst, r.red);
    for ([8][4]f32{
        .{ 25.5, -5.2, 25.5, 2.6 },      .{ 37.5, -5.2, 37.5, 2.6 },      .{ -5.2, 25.5, 2.6, 25.5 },      .{ -5.2, 37.5, 2.6, 37.5 },
        .{ 110.5, 153.2, 110.5, 145.4 }, .{ 122.5, 153.2, 122.5, 145.4 }, .{ 153.2, 110.5, 145.4, 110.5 }, .{ 153.2, 122.5, 145.4, 122.5 },
    }) |fp| {
        const pos = Vec2.init(fp[0], fp[1]);
        const tap = Vec2.init(fp[2], fp[3]);
        const fy = T.floor(pos);
        try aerospace.addSolarPanelUnit(m, sim3(pos, fy), aerospace.sun_panel_yaw, 3.35, 2.00, 1.02, 0.48, true);
        try bm(m, sim3(pos, fy + 0.10), sim3(tap, T.floor(tap) + 0.10), 0.12, 0.08, s_cable);
    }
}

fn buildObjectivePits(m: *CadMesh, cfg: params.MapArch) !void {
    for ([2]struct { center: Vec2, well: Vec2, crane: Vec2, boom: Vec2, seed: u32 }{
        .{ .center = baron_pit, .well = .{ .x = 49.0, .y = 102.0 }, .crane = .{ .x = 41.2, .y = 104.2 }, .boom = .{ .x = 0.72, .y = -0.69 }, .seed = cfg.seed + 307 },
        .{ .center = dragon_pit, .well = .{ .x = 98.0, .y = 46.0 }, .crane = .{ .x = 104.8, .y = 41.8 }, .boom = .{ .x = -0.72, .y = 0.69 }, .seed = cfg.seed + 419 },
    }) |pt| {
        const y_pit = T.floor(pt.well);
        const xz = chunker.simToXZ(pt.well);
        try ops.addArcs(m, xz, &.{
            ops.ar(3.16, 3.74, 0, std.math.tau, y_pit - 0.12, y_pit + 0.08, 36, s_conc_p, null),
            ops.ar(2.38, 3.18, 0, std.math.tau, y_pit - 0.08, y_pit + 0.05, 36, s_tech_p, null),
            ops.ar(2.18, 2.40, 0, std.math.tau, y_pit - 0.02, y_pit + 0.085, 36, s_lumen, null),
            ops.ar(1.08, 1.22, 0, std.math.tau, y_pit - 0.02, y_pit + 0.035, 28, s_lumen, null),
        });
        for (0..8) |ri| {
            const ang = @as(f32, @floatFromInt(ri)) * std.math.tau / 8.0 + 0.20;
            try bm(m, v3(xz.x + @cos(ang) * 2.40, y_pit + 0.06, xz.y + @sin(ang) * 2.40), v3(xz.x + @cos(ang) * 3.70, y_pit + 0.08, xz.y + @sin(ang) * 3.70), 0.20, 0.07, s_steel);
        }
        try ops.addCyls(m, xz, &.{ ops.cy(0, 0, y_pit - 0.35, y_pit + 0.14, 0.64, 0.52, 8, 0.05, s_tech_p, null), ops.cy(0, 0, y_pit + 0.12, y_pit + 0.30, 0.38, 0.28, 8, 0.03, s_steel, s_tech_p), ops.cy(0, 0, y_pit + 0.24, y_pit + 2.44, 0.14, 0.04, 6, 0.02, s_lumen, null) });
        for (0..3) |pi| {
            const pa = @as(f32, @floatFromInt(pi)) * std.math.tau / 3.0 + 0.35;
            try bm(m, v3(xz.x + @cos(pa) * 0.44, y_pit + 0.10, xz.y + @sin(pa) * 0.44), v3(xz.x + @cos(pa) * 0.21, y_pit + 0.96, xz.y + @sin(pa) * 0.21), 0.055, 0.055, s_steel);
        }
        const bang = std.math.atan2(-pt.boom.y, -pt.boom.x);
        for ([_]f32{ -1.36, -0.82, -0.32, 0.32, 0.82, 1.36 }) |da| if (findPitDryRim(pt.center, bang + da, -0.22, 0.95)) |bs| try ops.xformBoxes(m, bs, T.floor(bs) + 0.55, bang + da, &.{ ops.bx(0, 0.05, 0, 0.32, 0.62, 0.36, s_conc_p, null, 0.05), ops.bx(0, 0.72, 0, 0.24, 0.14, 0.28, s_steel, s_tech_p, 0.03) });
        if (findPitDryRim(pt.center, bang, -0.55, 1.20)) |cat| try buildPitCatwalkGantry(m, cat, pt.center, T.floor(cat) + 1.85);
        for ([_]f32{ -1.12, -0.40, 0.40, 1.12 }) |da| if (findPitDryRim(pt.center, bang + da, -0.45, 1.15)) |ps| try buildSpotlightPylon(m, ps, pt.center);
        if (cfg.pit_crane_enable) try buildTowerCrane(m, pt.crane, pt.boom, T.floor(pt.crane) + 1.85, cfg.pit_crane_h, cfg.pit_crane_boom, 0.94, 0.098, pt.seed);
    }
    if (cfg.pit_crane_enable) {
        const sp = Vec2{ .x = 45.5, .y = 76.5 };
        try buildTowerCrane(m, sp, .{ .x = 0.78, .y = 0.62 }, T.floor(sp) + (if (T.wall(sp) < 0.0) @as(f32, 1.60) else 0.45), @max(5.8, cfg.pit_crane_h * 0.74), @max(6.0, cfg.pit_crane_boom * 0.76), 0.76, 0.082, cfg.seed + 523);
    }
}

fn findPitDryRim(center: Vec2, ang_sim: f32, max_wall: f32, min_water: f32) ?Vec2 {
    const ca = @cos(ang_sim);
    const sa = @sin(ang_sim);
    var r_cur: f32 = 5.8;
    while (r_cur <= 13.5) : (r_cur += 0.25) {
        const pt = Vec2.init(center.x + ca * r_cur, center.y + sa * r_cur);
        if (T.wall(pt) <= max_wall and T.water(pt) >= min_water) return pt;
    }
    return null;
}

fn buildPitCatwalkGantry(m: *CadMesh, anchor_sim: Vec2, aim_sim: Vec2, deck_y: f32) !void {
    const dir = aim_sim.sub(anchor_sim).norm();
    const vs = m.verts.items.len;
    try m.addBoxBeveled(v3(-0.45, -0.35, 0), v3(0.55, 0.72, 1.05), 0.05, s_conc_p, s_conc_p);
    for ([_]f32{ -0.68, 0.68 }) |bz| {
        try ops.ibm(m, v3(-0.55, -0.14, bz), v3(1.65, -0.14, bz), 0.14, 0.20, 0.03, s_steel);
        try bm(m, v3(-0.15, -1.05, bz), v3(1.38, -0.20, bz), 0.09, 0.09, s_steel);
        for ([_]f32{ 0.0, 0.80, 1.60 }) |px| try m.addBox(v3(px, 0.44, bz * 1.12), v3(0.035, 0.42, 0.035), s_steel, s_steel);
        try bm(m, v3(-0.08, 0.84, bz * 1.12), v3(1.64, 0.84, bz * 1.12), 0.04, 0.04, s_steel);
        try bm(m, v3(-0.08, 0.44, bz * 1.12), v3(1.64, 0.44, bz * 1.12), 0.025, 0.025, s_steel);
    }
    try bm(m, v3(1.62, 0.84, -0.78), v3(1.62, 0.84, 0.78), 0.04, 0.04, s_steel);
    try ops.addBoxes(m, &.{ ops.bx(0.60, 0.0, 0, 1.06, 0.055, 0.80, s_tech_p, null, 0.015), ops.bx(1.56, -0.10, 0, 0.04, 0.04, 0.56, s_lamp, null, 0) });
    ops.xformSim(m, vs, anchor_sim, deck_y, std.math.atan2(dir.y, dir.x));
}

fn buildSpotlightPylon(m: *CadMesh, sim_pos: Vec2, aim_sim: Vec2) !void {
    const by = T.floor(sim_pos) + (if (T.wall(sim_pos) < 0.0) @as(f32, 0.95) else 0.0);
    const to_pit = aim_sim.sub(sim_pos).norm();
    const vs = m.verts.items.len;
    try bm(m, v3(-0.14, 0.48, -0.20), v3(0.72, 2.78, -0.14), 0.10, 0.10, s_steel);
    try bm(m, v3(-0.14, 0.48, 0.20), v3(0.72, 2.78, 0.14), 0.10, 0.10, s_steel);
    try bm(m, v3(0.28, 1.62, -0.18), v3(0.28, 1.62, 0.18), 0.08, 0.08, s_steel);
    try ops.addBoxes(m, &.{ ops.bx(0, -0.35, 0, 0.46, 0.95, 0.46, s_conc_p, null, 0.04), ops.bx(0.82, 2.86, 0, 0.24, 0.18, 0.34, s_tech_p, s_steel, 0.03), ops.bx(1.06, 2.80, -0.14, 0.04, 0.09, 0.10, s_lumen, null, 0), ops.bx(1.06, 2.80, 0.14, 0.04, 0.09, 0.10, s_lumen, null, 0) });
    ops.xformSim(m, vs, sim_pos, by, std.math.atan2(to_pit.y, to_pit.x));
}

fn buildTowerCrane(m: *CadMesh, sim_pos: Vec2, boom_dir: Vec2, y_anchor: f32, mast_h: f32, boom_len: f32, mast_w: f32, chord_t: f32, seed: u32) !void {
    const bw = sim3(sim_pos, y_anchor);
    const tw = bw.add(v3(0, mast_h, 0));
    const bdir = v3(boom_dir.x, 0, -boom_dir.y).norm();
    const sdir = ops.y_up.cross(bdir).norm();
    const btip = tw.add(bdir.mul(boom_len)).add(v3(0, 0.38, 0));
    const ctip = tw.sub(bdir.mul(boom_len * 0.38));
    const apex = tw.add(v3(0, 2.05, 0));
    const yaw = std.math.atan2(boom_dir.y, boom_dir.x);
    const hm = mast_w * 0.5;
    try ops.addBoxes(m, &.{ ops.bx(bw.x, bw.y - 0.95, bw.z, 1.26, 1.15, 1.26, s_conc_p, s_conc_p, 0.07), ops.bx(bw.x, bw.y + 0.10, bw.z, 0.78, 0.16, 0.78, s_tech_p, s_steel, 0.04) });
    for ([_]f32{ -1.0, 1.0 }) |sx| for ([_]f32{ -1.0, 1.0 }) |sz| try bm(m, bw.add(v3(sx * 1.08, 0.18, sz * 1.08)), bw.add(v3(sx * hm, 1.25, sz * hm)), 0.09, 0.09, s_steel);
    try addRubblePile(m, sim_pos, y_anchor - 0.10, 1.85, 0.62, 6, seed, s_ruin_p);
    try ops.addTruss(m, bw, tw, mast_w, mast_w, chord_t, @max(6, @as(usize, @intFromFloat(@round(mast_h / 0.85)))), s_steel);
    const lo = sdir.mul(hm + 0.16);
    try ops.addBeam(m, bw.add(lo), tw.add(lo), 0.04, 0.04, bdir, s_steel);
    try ops.addCylinder(m, .{ .x = tw.x, .y = tw.z }, tw.y - 0.42, tw.y - 0.08, hm * 1.32, hm * 1.26, 12, 0.04, s_tech_p, s_steel);
    const vc = m.verts.items.len;
    try ops.addBoxes(m, &.{ ops.bx(0, -0.34, 0, 0.68, 0.18, 0.54, s_tech_p, s_steel, 0.03), ops.bx(0, 0.42, 0, 0.72, 0.09, 0.56, s_conc_p, s_steel, 0.025), ops.bx(0.06, 0.06, 0, 0.58, 0.28, 0.48, s_glass, null, 0), ops.bx(0.68, -0.32, 0, 0.05, 0.07, 0.22, s_lamp, null, 0) });
    for ([_]f32{ -0.58, 0.62 }) |mx| for ([_]f32{ -0.49, 0.49 }) |mz| try m.addBox(v3(mx, 0.06, mz), v3(0.04, 0.30, 0.04), s_steel, s_steel);
    m.transformRange(vc, tw.add(sdir.mul(hm + 0.56)).add(bdir.mul(0.54)).sub(v3(0, 0.24, 0)), yaw);
    try ops.addTruss(m, tw, btip, mast_w * 0.74, mast_w * 0.80, chord_t * 0.80, @max(8, @as(usize, @intFromFloat(@round(boom_len / 0.72)))), s_steel);
    try ops.addTruss(m, ctip, tw, mast_w * 0.72, mast_w * 0.64, chord_t * 0.78, 5, s_steel);
    try ops.addBoxes(m, &.{ ops.bx(btip.x, btip.y, btip.z, 0.32, 0.28, 0.28, s_rust, s_steel, 0.03), ops.bx(btip.x, btip.y + 0.34, btip.z, 0.08, 0.10, 0.08, s_beacon, null, 0) });
    const vr = m.verts.items.len;
    try ops.addBoxes(m, &.{ ops.bx(0.0, -0.58, 0, 0.92, 0.07, 0.76, s_steel, null, 0.02), ops.bx(-0.92, 0.0, 0, 0.06, 0.60, 0.74, s_rust, s_steel, 0.02) });
    for (0..4) |wi| {
        const ox = -0.66 + @as(f32, @floatFromInt(wi)) * 0.44;
        try m.addBoxBeveled(v3(ox, 0.02, 0), v3(0.17, 0.56, 0.68), 0.035, s_conc_p, s_conc_p);
        try m.addBox(v3(ox, 0.62, 0), v3(0.06, 0.06, 0.24), s_steel, s_steel);
    }
    m.transformRange(vr, ctip.add(bdir.mul(1.02)).sub(v3(0, 0.06, 0)), yaw);
    const coff = [4]Vec3{ bdir.mul(-hm * 0.85).sub(sdir.mul(hm * 0.85)), bdir.mul(hm * 0.85).sub(sdir.mul(hm * 0.85)), bdir.mul(hm * 0.85).add(sdir.mul(hm * 0.85)), bdir.mul(-hm * 0.85).add(sdir.mul(hm * 0.85)) };
    const acap = apex.add(v3(0, 0.14, 0));
    for (0..4) |ci| {
        try ops.addBeam(m, tw.add(coff[ci]), apex, chord_t * 0.85, chord_t * 0.85, bdir, s_steel);
        try bm(m, tw.add(coff[ci].mul(0.5)).add(v3(0, 1.02, 0)), tw.add(coff[(ci + 1) % 4].mul(0.5)).add(v3(0, 1.02, 0)), chord_t * 0.58, chord_t * 0.58, s_steel);
    }
    try ops.addBoxes(m, &.{ ops.bx(acap.x, acap.y, acap.z, 0.24, 0.16, 0.24, s_tech_p, s_steel, 0.03), ops.bx(acap.x, acap.y + 0.58, acap.z, 0.11, 0.13, 0.11, s_beacon, null, 0) });
    try ops.addBeam(m, acap.add(v3(0, 0.16, 0)), acap.add(v3(0, 0.52, 0)), 0.05, 0.05, bdir, s_steel);
    const jfar = tw.add(bdir.mul(boom_len * 0.90)).add(v3(0, 0.66, 0));
    const soff = sdir.mul(mast_w * 0.32);
    for ([5]struct { a: Vec3, b: Vec3, sag: f32, r: f32, st: usize }{
        .{ .a = apex.add(soff), .b = jfar.add(soff), .sag = 0.07, .r = 0.032, .st = 6 },
        .{ .a = apex.sub(soff), .b = jfar.sub(soff), .sag = 0.07, .r = 0.032, .st = 6 },
        .{ .a = apex, .b = tw.add(bdir.mul(boom_len * 0.52)).add(v3(0, 0.48, 0)), .sag = 0.04, .r = 0.028, .st = 5 },
        .{ .a = apex.add(soff), .b = ctip.add(soff).add(v3(0, 0.28, 0)), .sag = 0.04, .r = 0.032, .st = 5 },
        .{ .a = apex.sub(soff), .b = ctip.sub(soff).add(v3(0, 0.28, 0)), .sag = 0.04, .r = 0.032, .st = 5 },
    }) |cb| try ops.addCable(m, cb.a, cb.b, cb.sag, cb.r, cb.st, s_cable);
    const tp = tw.add(bdir.mul(boom_len * 0.66)).sub(v3(0, mast_w * 0.36, 0));
    const vt = m.verts.items.len;
    try m.addBoxBeveled(v3(0, 0, 0), v3(0.46, 0.16, 0.42), 0.03, s_tech_p, s_steel);
    m.transformRange(vt, tp, yaw);
    const ro = sdir.mul(0.11);
    const hp = tp.sub(v3(0, @min(4.2, mast_h * 0.50), 0));
    try ops.addBeam(m, tp.add(ro), hp.add(ro), 0.026, 0.026, bdir, s_cable);
    try ops.addBeam(m, tp.sub(ro), hp.sub(ro), 0.026, 0.026, bdir, s_cable);
    const vh = m.verts.items.len;
    try ops.addBoxes(m, &.{ ops.bx(0, 0, 0, 0.24, 0.24, 0.16, s_rust, s_steel, 0.03), ops.bx(0, -0.34, 0, 0.08, 0.16, 0.08, s_steel, null, 0.02), ops.bx(0.12, -0.46, 0, 0.14, 0.06, 0.07, s_steel, null, 0.02) });
    m.transformRange(vh, hp, yaw);
}

fn addRubblePile(m: *CadMesh, center_sim: Vec2, y_ref: ?f32, radius: f32, d_min: f32, count: usize, seed: u32, ruin_s: Surf) !void {
    const P = struct { ka: f32, ya: f32, kd: f32, yd: f32, sd: u32, x0: f32, xr: f32, kx: f32, yx: f32, sx: u32, y0: f32, yr: f32, ky: f32, yy: f32, sy: u32, z0: f32, zr: f32, kz: f32, yz: f32, sz: u32, yk: f32, bv: f32 };
    const p: P = if (y_ref != null)
        .{ .ka = 4.7, .ya = 2.1, .kd = 3.1, .yd = 6.3, .sd = 19, .x0 = 0.24, .xr = 0.34, .kx = 6.7, .yx = 1.9, .sx = 37, .y0 = 0.14, .yr = 0.22, .ky = 4.1, .yy = 8.3, .sy = 53, .z0 = 0.22, .zr = 0.32, .kz = 9.3, .yz = 3.7, .sz = 67, .yk = 0.55, .bv = 0.03 }
    else
        .{ .ka = 4.3, .ya = 1.1, .kd = 2.9, .yd = 5.7, .sd = 17, .x0 = 0.28, .xr = 0.42, .kx = 7.1, .yx = 2.3, .sx = 31, .y0 = 0.16, .yr = 0.26, .ky = 3.7, .yy = 9.1, .sy = 47, .z0 = 0.26, .zr = 0.38, .kz = 8.9, .yz = 4.9, .sz = 61, .yk = 0.62, .bv = 0.035 };
    for (0..count) |ri| {
        const fi: f32 = @floatFromInt(ri);
        const a = ops.hash1(fi * p.ka, p.ya, seed) * std.math.tau;
        const d = (d_min + (1.0 - d_min) * ops.hash1(fi * p.kd, p.yd, seed + p.sd)) * radius;
        const sp = Vec2.init(center_sim.x + @cos(a) * d, center_sim.y + @sin(a) * d);
        const sx = p.x0 + p.xr * ops.hash1(fi * p.kx, p.yx, seed + p.sx);
        const sy = p.y0 + p.yr * ops.hash1(fi * p.ky, p.yy, seed + p.sy);
        const sz = p.z0 + p.zr * ops.hash1(fi * p.kz, p.yz, seed + p.sz);
        const vs = m.verts.items.len;
        try m.addBoxBeveled(v3(0, sy * p.yk, 0), v3(sx, sy, sz), p.bv, ruin_s, ruin_s);
        ops.xformSim(m, vs, sp, y_ref orelse T.floor(sp), a);
    }
}
