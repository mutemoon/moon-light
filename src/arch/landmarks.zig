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

pub const dragon_pit = Vec2{ .x = 98.0, .y = 48.0 };
pub const baron_pit = Vec2{ .x = 48.0, .y = 98.0 };

fn hash1(x: f32, y: f32, seed: u32) f32 {
    const s = @sin(x * 127.1 + y * 311.7 + @as(f32, @floatFromInt(seed)) * 17.3) * 43758.547;
    return s - @floor(s);
}

pub fn buildAll(m: *CadMesh, cfg: params.MapArch) !void {
    try buildBastions(m, cfg);
    if (cfg.overpass_enable) try buildCornerOverpasses(m, cfg);
    try buildLunarSolarFarms(m, cfg);
    try buildObjectivePits(m, cfg);
}

fn buildBastions(m: *CadMesh, cfg: params.MapArch) !void {
    const BastionSpec = struct { pos: Vec2, out_dir: Vec2 };
    const spots = [4]BastionSpec{
        .{ .pos = .{ .x = -4.5, .y = 47.0 }, .out_dir = .{ .x = -1.0, .y = 0.0 } },
        .{ .pos = .{ .x = 47.0, .y = -4.5 }, .out_dir = .{ .x = 0.0, .y = -1.0 } },
        .{ .pos = .{ .x = 101.0, .y = 152.5 }, .out_dir = .{ .x = 0.0, .y = 1.0 } },
        .{ .pos = .{ .x = 152.5, .y = 101.0 }, .out_dir = .{ .x = 1.0, .y = 0.0 } },
    };

    const conc_side: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 2.6, .ao = 0.96 };
    const conc_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 5.5, .ao = 1.00 };
    const ruin_s: Surf = .{ .mat = .clay, .band = .ruin_concrete, .u_scale = 2.2, .ao = 0.90 };
    const flute_s: Surf = .{ .mat = .wood, .band = .fluted_steel, .u_scale = 1.5, .ao = 0.90 };
    const tech_s: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.6, .ao = 0.86 };
    const steel_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.2, .ao = 0.92 };
    const pipe_s: Surf = .{ .mat = .hemp, .band = .industrial_pipe, .u_scale = 1.4, .ao = 0.90 };

    const r: f32 = @min(cfg.bastion_r, 3.05) * 0.96;
    const h = @max(cfg.bastion_h, 6.20);

    for (spots, 0..) |bs, idx| {
        const base_y = T.floor(bs.pos);
        const y0 = base_y - 1.55;
        const xz = chunker.simToXZ(bs.pos);
        const light_s: Surf = .{ .mat = if (idx < 2) .lumen else .ms_crimson, .band = null, .ao = 1.0 };

        try ops.addCylinder(m, xz, y0, base_y + 0.82, r * 1.36, r * 1.22, 8, 0.16, conc_side, conc_top);
        try ops.addCylinder(m, xz, base_y + 0.78, base_y + 1.34, r * 1.16, r * 1.10, 16, 0.12, conc_side, conc_top);

        try ops.addCylinder(m, xz, base_y + 1.26, base_y + h * 0.50, r * 1.05, r * 0.96, 20, 0.14, conc_side, conc_top);
        try ops.addCylinder(m, xz, base_y + h * 0.48, base_y + h * 0.78, r * 0.85, r * 0.83, 20, 0.08, flute_s, tech_s);
        try ops.addCylinder(m, xz, base_y + h * 0.76, base_y + h, r * 0.96, r * 0.92, 20, 0.14, conc_side, conc_top);

        try ops.addArcRing(m, xz, r * 0.81, r * 0.87, 0, std.math.tau, base_y + h * 0.60, base_y + h * 0.74, 20, tech_s, tech_s);
        for (0..8) |vi| {
            const va = @as(f32, @floatFromInt(vi)) * std.math.tau / 8.0;
            try ops.addArcRing(m, xz, r * 0.86, r * 0.90, va - 0.18, va + 0.18, base_y + h * 0.66, base_y + h * 0.70, 3, light_s, light_s);
            const ve = m.verts.items.len;
            try m.addBoxBeveled(Vec3.init(r * 0.90, base_y + h * 0.74, 0), Vec3.init(0.20, 0.075, 0.48), 0.02, conc_top, conc_top);
            try m.addBoxBeveled(Vec3.init(r * 0.89, base_y + h * 0.60, 0), Vec3.init(0.18, 0.065, 0.44), 0.02, steel_s, steel_s);
            m.transformRange(ve, Vec3.init(xz.x, 0, xz.y), -va);
        }

        for (0..8) |fi| {
            const ang = @as(f32, @floatFromInt(fi)) * std.math.tau / 8.0 + std.math.pi / 8.0;
            const vs = m.verts.items.len;
            try m.addBoxBeveled(Vec3.init(r * 0.96, base_y + h * 0.45, 0), Vec3.init(0.44, h * 0.45, 0.24), 0.05, conc_side, conc_top);
            try m.addBoxBeveled(Vec3.init(r * 1.22, base_y + h * 0.21, 0), Vec3.init(0.26, h * 0.21, 0.20), 0.04, conc_side, conc_top);
            try ops.addBeam(m, Vec3.init(r * 1.24, base_y + h * 0.38, 0), Vec3.init(r * 0.82, base_y + h * 0.78, 0), 0.14, 0.14, Vec3.init(0, 1, 0), steel_s);
            try ops.addBeam(m, Vec3.init(r * 1.24, base_y + h * 0.74, 0), Vec3.init(r * 0.86, base_y + h * 0.40, 0), 0.11, 0.11, Vec3.init(0, 1, 0), steel_s);
            try m.addBoxBeveled(Vec3.init(r * 0.98, base_y + h * 0.89, 0), Vec3.init(0.46, 0.08, 0.27), 0.02, steel_s, steel_s);
            m.transformRange(vs, Vec3.init(xz.x, 0, xz.y), -ang);
        }

        try ops.addArcRing(m, xz, r * 0.74, r * 0.93, 0, std.math.tau, base_y + h - 0.04, base_y + h + 0.34, 20, conc_side, conc_top);
        for (0..8) |ci| {
            const ca0 = @as(f32, @floatFromInt(ci)) * std.math.tau / 8.0 + 0.10;
            const ca1 = ca0 + (std.math.tau / 8.0 - 0.20);
            try ops.addArcRing(m, xz, r * 0.76, r * 0.93, ca0, ca1, base_y + h + 0.32, base_y + h + 0.72, 3, conc_side, conc_top);
        }
        try ops.addCylinder(m, xz, base_y + h - 0.04, base_y + h + 0.68, r * 0.54, r * 0.48, 16, 0.08, tech_s, conc_top);
        const dome1 = Vec2{ .x = xz.x - 0.36, .y = xz.y + 0.30 };
        try ops.addCylinder(m, dome1, base_y + h + 0.64, base_y + h + 1.04, 0.72, 0.48, 12, 0.09, conc_top, conc_top);
        try ops.addCylinder(m, dome1, base_y + h + 1.00, base_y + h + 1.18, 0.44, 0.24, 12, 0.05, steel_s, steel_s);
        const dome2 = Vec2{ .x = xz.x + 0.52, .y = xz.y + 0.40 };
        try ops.addCylinder(m, dome2, base_y + h + 0.64, base_y + h + 0.92, 0.40, 0.26, 10, 0.05, steel_s, conc_top);

        const m_base = Vec3.init(xz.x + 0.48, base_y + h + 0.64, xz.y - 0.44);
        try ops.addBeam(m, m_base, m_base.add(Vec3.init(0, 1.95, 0)), 0.10, 0.10, Vec3.init(1, 0, 0), steel_s);
        try ops.addBeam(m, m_base.add(Vec3.init(-0.42, 1.55, 0)), m_base.add(Vec3.init(0.42, 1.55, 0)), 0.055, 0.055, Vec3.init(0, 1, 0), steel_s);
        const v_dish = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(0, 0, 0), Vec3.init(0.42, 0.26, 0.065), 0.02, conc_top, steel_s);
        m.transformRange(v_dish, m_base.add(Vec3.init(0, 1.18, 0)), @as(f32, @floatFromInt(idx)) * 1.57 + 0.6);

        for ([_]f32{ 0.0, 2.094, 4.188 }) |pa| {
            const p_ang = pa + 0.38;
            const dx = @cos(p_ang);
            const dz = @sin(p_ang);
            const c_pts = [4]Vec3{
                Vec3.init(xz.x + dx * (r * 1.22), base_y + 0.62, xz.y + dz * (r * 1.22)),
                Vec3.init(xz.x + dx * (r * 1.08), base_y + h * 0.42, xz.y + dz * (r * 1.08)),
                Vec3.init(xz.x + dx * (r * 0.94), base_y + h * 0.72, xz.y + dz * (r * 0.94)),
                Vec3.init(xz.x + dx * (r * 0.78), base_y + h * 0.80, xz.y + dz * (r * 0.78)),
            };
            try ops.addPipe(m, &c_pts, 0.13, 6, 1, pipe_s);
        }

        const out_rub = Vec2{ .x = bs.pos.x + bs.out_dir.x * (r * 1.55), .y = bs.pos.y + bs.out_dir.y * (r * 1.55) };
        try addRubblePile(m, out_rub, 2.4, 5, cfg.seed + @as(u32, @intCast(idx)) * 37 + 11, ruin_s);
    }
}

fn buildCornerOverpasses(m: *CadMesh, cfg: params.MapArch) !void {
    const conc_side: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 2.6, .ao = 0.97 };
    const conc_curb: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 2.4, .ao = 1.00 };
    const ruin_s: Surf = .{ .mat = .clay, .band = .ruin_concrete, .u_scale = 2.2, .ao = 0.90 };
    const s_dark_conc: Surf = .{ .mat = .stone, .band = .ruin_concrete, .u_scale = 2.0, .ao = 0.62 };
    const flute_s: Surf = .{ .mat = .wood, .band = .fluted_steel, .u_scale = 1.4, .ao = 0.88 };
    const steel_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.4, .ao = 0.90 };
    const cable_s: Surf = .{ .mat = .soot, .band = null, .ao = 0.85 };
    const tech_s: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.4, .ao = 0.82 };
    const pit_dark: Surf = .{ .mat = .lacquer, .band = null, .ao = 0.50 };
    const lamp_s: Surf = .{ .mat = .lamp, .band = null, .ao = 1.0 };

    const gates = [2]struct { p: Vec2, yaw: f32, seed: u32 }{
        .{ .p = .{ .x = 13.5, .y = 134.5 }, .yaw = std.math.pi * 0.25, .seed = cfg.seed + 101 },
        .{ .p = .{ .x = 134.5, .y = 13.5 }, .yaw = std.math.pi * 0.25, .seed = cfg.seed + 211 },
    };

    for (gates) |g| {
        const y0 = T.floor(g.p);
        const wpos = chunker.simToWorld(g.p, y0);
        const v_start = m.verts.items.len;

        for ([_]f32{ -6.75, 6.75 }) |ax| {
            try m.addBoxBeveled(Vec3.init(ax, 0.08, 0), Vec3.init(1.48, 0.82, 2.52), 0.07, conc_curb, conc_curb);
            try m.addBoxBeveled(Vec3.init(ax, 2.26, 0), Vec3.init(1.20, 2.08, 2.24), 0.07, conc_side, conc_curb);
            try m.addBoxBeveled(Vec3.init(ax, 4.30, 0), Vec3.init(1.06, 0.18, 2.08), 0.04, flute_s, tech_s);
            const port_x = ax + (if (ax > 0) @as(f32, 1.16) else @as(f32, -1.16));
            try m.addBox(Vec3.init(port_x, 2.34, 0.22), Vec3.init(0.14, 0.42, 0.92), tech_s, tech_s);
        }

        try m.addBoxBeveled(Vec3.init(0, 4.92, 0), Vec3.init(8.46, 0.26, 2.52), 0.05, conc_side, conc_side);
        for ([_]f32{ -2.42, 2.42 }) |pz| {
            try m.addBoxBeveled(Vec3.init(0, 5.23, pz), Vec3.init(8.42, 0.075, 0.11), 0.025, conc_curb, conc_curb);
        }
        try m.addBox(Vec3.init(0, 5.182, 0), Vec3.init(0.035, 0.008, 2.26), conc_curb, conc_curb);

        try m.addBox(Vec3.init(0, 4.58, 0), Vec3.init(8.26, 0.09, 2.32), tech_s, tech_s);
        for ([_]f32{ -2.43, 2.43 }) |lz| {
            try m.addBox(Vec3.init(0, 4.62, lz), Vec3.init(8.38, 0.048, 0.055), lamp_s, lamp_s);
        }
        for ([_]f32{ -8.38, 8.38 }) |lx| {
            try m.addBox(Vec3.init(lx, 4.62, 0), Vec3.init(0.055, 0.048, 2.43), lamp_s, lamp_s);
        }

        for ([_]f32{ -1.36, 1.36 }) |bz| {
            try m.addBoxBeveled(Vec3.init(0, 4.38, bz), Vec3.init(6.15, 0.14, 0.24), 0.025, flute_s, steel_s);
        }

        for ([_]f32{ -1.0, 1.0 }) |sx| {
            const side_seed = g.seed + @as(u32, if (sx > 0) 17 else 43);

            try m.addBox(Vec3.init(sx * 10.15, -0.26, 0.08), Vec3.init(1.52, 0.26, 1.88), pit_dark, pit_dark);
            try m.addBoxBeveled(Vec3.init(sx * 10.15, 0.26, -1.68), Vec3.init(1.75, 0.72, 0.28), 0.04, s_dark_conc, ruin_s);
            try m.addBoxBeveled(Vec3.init(sx * 10.15, 0.12, 1.72), Vec3.init(1.68, 0.56, 0.26), 0.04, s_dark_conc, ruin_s);
            try m.addBoxBeveled(Vec3.init(sx * 8.62, 0.34, 0.06), Vec3.init(0.30, 0.82, 1.62), 0.04, s_dark_conc, s_dark_conc);
            try m.addBoxBeveled(Vec3.init(sx * 11.68, 0.30, 0.04), Vec3.init(0.32, 0.78, 1.56), 0.04, s_dark_conc, s_dark_conc);

            try m.addBoxBeveled(Vec3.init(sx * 8.42, 1.52, 0.12), Vec3.init(0.70, 1.84, 1.58), 0.06, ruin_s, conc_curb);
            try m.addBoxBeveled(Vec3.init(sx * 9.02, 0.96, -0.44), Vec3.init(0.44, 1.26, 0.76), 0.05, ruin_s, s_dark_conc);
            try m.addBoxBeveled(Vec3.init(sx * 12.12, 1.38, -0.04), Vec3.init(1.02, 1.72, 1.54), 0.06, ruin_s, conc_curb);
            try m.addBoxBeveled(Vec3.init(sx * 11.18, 0.84, 0.48), Vec3.init(0.50, 1.14, 0.72), 0.05, ruin_s, s_dark_conc);

            try addWeldedRebarGrid(m, Vec3.init(sx * 9.00, 2.38, 0.16), Vec3.init(sx, 0, 0), Vec3.init(0, 0, 1), 1.68, 1.40, 0.76, side_seed, steel_s);
            try addWeldedRebarGrid(m, Vec3.init(sx * 11.20, 2.15, -0.06), Vec3.init(-sx, 0, 0), Vec3.init(0, 0, 1), 1.48, 1.24, 0.72, side_seed + 29, steel_s);

            for (0..5) |ci| {
                const fc = @as(f32, @floatFromInt(ci)) - 2.0;
                const p_a = Vec3.init(sx * 7.82, 2.44 + fc * 0.09, 0.32 + fc * 0.24);
                const p_b = Vec3.init(sx * 11.72, 1.98 - fc * 0.08, 0.16 + fc * 0.22);
                try ops.addCable(m, p_a, p_b, 1.05 + @abs(fc) * 0.20, 0.050, 8, cable_s);
            }
            try ops.addCable(m, Vec3.init(sx * 8.15, 2.05, 1.25), Vec3.init(sx * 9.95, -0.14, 2.65), 0.42, 0.048, 6, cable_s);
            try ops.addCable(m, Vec3.init(sx * 8.20, 1.78, 0.92), Vec3.init(sx * 10.45, -0.16, 2.35), 0.36, 0.046, 6, cable_s);

            const slabs = [5]struct { p: Vec3, half: Vec3, yaw: f32 }{
                .{ .p = Vec3.init(sx * 9.78, 0.01, 0.78), .half = Vec3.init(0.76, 0.13, 0.56), .yaw = 0.32 * sx },
                .{ .p = Vec3.init(sx * 10.68, -0.02, -0.62), .half = Vec3.init(0.68, 0.12, 0.52), .yaw = -0.45 * sx },
                .{ .p = Vec3.init(sx * 10.05, -0.01, 2.15), .half = Vec3.init(0.74, 0.12, 0.48), .yaw = 0.74 * sx },
                .{ .p = Vec3.init(sx * 9.18, -0.02, -1.95), .half = Vec3.init(0.62, 0.11, 0.44), .yaw = -0.58 * sx },
                .{ .p = Vec3.init(sx * 11.15, -0.03, 2.55), .half = Vec3.init(0.54, 0.10, 0.40), .yaw = 0.22 * sx },
            };
            for (slabs) |sl| {
                const v_sl = m.verts.items.len;
                try m.addBoxBeveled(Vec3.init(0, 0, 0), sl.half, 0.025, ruin_s, conc_curb);
                m.transformRange(v_sl, sl.p, sl.yaw);
            }
        }

        m.transformRange(v_start, wpos, g.yaw);
    }
}

fn buildLunarSolarFarms(m: *CadMesh, cfg: params.MapArch) !void {
    _ = cfg;
    const cable_s: Surf = .{ .mat = .soot, .band = null, .ao = 0.85 };

    try aerospace.addSolarFarmRow(m, .{ .x = 53.0, .y = -5.2 }, .{ .x = 1.0, .y = 0.0 }, 3, 4.5, .{ .x = 57.5, .y = 4.6 }, false);
    try aerospace.addSolarFarmRow(m, .{ .x = -5.2, .y = 53.5 }, .{ .x = 0.0, .y = 1.0 }, 3, 4.5, .{ .x = 4.6, .y = 58.0 }, false);
    try aerospace.addSolarFarmRow(m, .{ .x = 87.5, .y = 153.2 }, .{ .x = 1.0, .y = 0.0 }, 3, 4.5, .{ .x = 92.0, .y = 143.5 }, true);
    try aerospace.addSolarFarmRow(m, .{ .x = 153.2, .y = 85.5 }, .{ .x = 0.0, .y = 1.0 }, 3, 4.5, .{ .x = 143.5, .y = 90.0 }, true);

    const FlankSolar = struct { pos: Vec2, wall_tap: Vec2 };
    const flank_pairs = [8]FlankSolar{
        .{ .pos = .{ .x = 25.5, .y = -5.2 }, .wall_tap = .{ .x = 25.5, .y = 2.6 } },
        .{ .pos = .{ .x = 37.5, .y = -5.2 }, .wall_tap = .{ .x = 37.5, .y = 2.6 } },
        .{ .pos = .{ .x = -5.2, .y = 25.5 }, .wall_tap = .{ .x = 2.6, .y = 25.5 } },
        .{ .pos = .{ .x = -5.2, .y = 37.5 }, .wall_tap = .{ .x = 2.6, .y = 37.5 } },
        .{ .pos = .{ .x = 110.5, .y = 153.2 }, .wall_tap = .{ .x = 110.5, .y = 145.4 } },
        .{ .pos = .{ .x = 122.5, .y = 153.2 }, .wall_tap = .{ .x = 122.5, .y = 145.4 } },
        .{ .pos = .{ .x = 153.2, .y = 110.5 }, .wall_tap = .{ .x = 145.4, .y = 110.5 } },
        .{ .pos = .{ .x = 153.2, .y = 122.5 }, .wall_tap = .{ .x = 145.4, .y = 122.5 } },
    };
    for (flank_pairs) |fp| {
        const fy = T.floor(fp.pos);
        try aerospace.addSolarPanelUnit(
            m,
            chunker.simToWorld(fp.pos, fy),
            aerospace.sun_panel_yaw,
            3.35,
            2.00,
            1.02,
            0.48,
            true,
        );
        try ops.addBeam(
            m,
            chunker.simToWorld(fp.pos, fy + 0.10),
            chunker.simToWorld(fp.wall_tap, T.floor(fp.wall_tap) + 0.10),
            0.12,
            0.08,
            Vec3.init(0, 1, 0),
            cable_s,
        );
    }
}

fn buildObjectivePits(m: *CadMesh, cfg: params.MapArch) !void {
    const tech_s: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.4, .ao = 0.88 };
    const conc_s: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 1.8, .ao = 0.96 };
    const ruin_s: Surf = .{ .mat = .clay, .band = .ruin_concrete, .u_scale = 2.0, .ao = 0.90 };
    const steel_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.2, .ao = 0.92 };
    const cable_s: Surf = .{ .mat = .soot, .band = null, .ao = 0.85 };
    const glass_s: Surf = .{ .mat = .porcelain, .band = .glass_cove, .u_scale = 1.0, .ao = 0.96 };
    const rust_s: Surf = .{ .mat = .rust, .band = .structural_steel, .u_scale = 1.2, .ao = 0.92 };
    const lumen_s: Surf = .{ .mat = .lumen, .band = null, .ao = 1.0 };
    const beacon_s: Surf = .{ .mat = .ms_crimson, .band = null, .ao = 1.0 };
    const lamp_s: Surf = .{ .mat = .lamp, .band = null, .ao = 1.0 };

    const pits = [2]struct { center: Vec2, well: Vec2, crane_pos: Vec2, boom_dir: Vec2, seed: u32 }{
        .{ .center = baron_pit, .well = .{ .x = 49.0, .y = 102.0 }, .crane_pos = .{ .x = 41.2, .y = 104.2 }, .boom_dir = .{ .x = 0.72, .y = -0.69 }, .seed = cfg.seed + 307 },
        .{ .center = dragon_pit, .well = .{ .x = 98.0, .y = 46.0 }, .crane_pos = .{ .x = 104.8, .y = 41.8 }, .boom_dir = .{ .x = -0.72, .y = 0.69 }, .seed = cfg.seed + 419 },
    };

    for (pits) |pt| {
        const y_pit = T.floor(pt.well);
        const xz = chunker.simToXZ(pt.well);

        try ops.addArcRing(m, xz, 3.16, 3.74, 0, std.math.tau, y_pit - 0.12, y_pit + 0.08, 36, conc_s, conc_s);
        try ops.addArcRing(m, xz, 2.38, 3.18, 0, std.math.tau, y_pit - 0.08, y_pit + 0.05, 36, tech_s, tech_s);
        try ops.addArcRing(m, xz, 2.18, 2.40, 0, std.math.tau, y_pit - 0.02, y_pit + 0.085, 36, lumen_s, lumen_s);
        try ops.addArcRing(m, xz, 1.08, 1.22, 0, std.math.tau, y_pit - 0.02, y_pit + 0.035, 28, lumen_s, lumen_s);

        for (0..8) |ri| {
            const ang = @as(f32, @floatFromInt(ri)) * std.math.tau / 8.0 + 0.20;
            const dx = @cos(ang);
            const dz = @sin(ang);
            try ops.addBeam(
                m,
                Vec3.init(xz.x + dx * 2.40, y_pit + 0.06, xz.y + dz * 2.40),
                Vec3.init(xz.x + dx * 3.70, y_pit + 0.08, xz.y + dz * 3.70),
                0.20,
                0.07,
                Vec3.init(0, 1, 0),
                steel_s,
            );
        }

        try ops.addCylinder(m, xz, y_pit - 0.35, y_pit + 0.14, 0.64, 0.52, 8, 0.05, tech_s, tech_s);
        try ops.addCylinder(m, xz, y_pit + 0.12, y_pit + 0.30, 0.38, 0.28, 8, 0.03, steel_s, tech_s);
        try ops.addCylinder(m, xz, y_pit + 0.24, y_pit + 2.44, 0.14, 0.04, 6, 0.02, lumen_s, lumen_s);
        for (0..3) |pi| {
            const pa = @as(f32, @floatFromInt(pi)) * std.math.tau / 3.0 + 0.35;
            const pdx = @cos(pa);
            const pdz = @sin(pa);
            try ops.addBeam(
                m,
                Vec3.init(xz.x + pdx * 0.44, y_pit + 0.10, xz.y + pdz * 0.44),
                Vec3.init(xz.x + pdx * 0.21, y_pit + 0.96, xz.y + pdz * 0.21),
                0.055,
                0.055,
                Vec3.init(0, 1, 0),
                steel_s,
            );
        }

        const back_ang_sim = std.math.atan2(-pt.boom_dir.y, -pt.boom_dir.x);

        for ([_]f32{ -1.36, -0.82, -0.32, 0.32, 0.82, 1.36 }) |da| {
            const b_ang = back_ang_sim + da;
            const b_sim = findPitDryRim(pt.center, b_ang, -0.22, 0.95) orelse continue;
            const by = T.floor(b_sim) + 0.55;
            const vb = m.verts.items.len;
            try m.addBoxBeveled(Vec3.init(0, 0.05, 0), Vec3.init(0.32, 0.62, 0.36), 0.05, conc_s, conc_s);
            try m.addBoxBeveled(Vec3.init(0, 0.72, 0), Vec3.init(0.24, 0.14, 0.28), 0.03, steel_s, tech_s);
            m.transformRange(vb, chunker.simToWorld(b_sim, by), b_ang);
        }

        if (findPitDryRim(pt.center, back_ang_sim, -0.55, 1.20)) |cat_anchor| {
            try buildPitCatwalkGantry(m, cat_anchor, pt.center, T.floor(cat_anchor) + 1.85, conc_s, steel_s, tech_s, lamp_s);
        }

        for ([_]f32{ -1.12, -0.40, 0.40, 1.12 }) |da| {
            const p_ang = back_ang_sim + da;
            const p_sim = findPitDryRim(pt.center, p_ang, -0.45, 1.15) orelse continue;
            try buildSpotlightPylon(m, p_sim, pt.center, conc_s, steel_s, tech_s, lumen_s);
        }

        if (cfg.pit_crane_enable) {
            const y_anchor = T.floor(pt.crane_pos) + 1.85;
            try buildTowerCrane(
                m,
                pt.crane_pos,
                pt.boom_dir,
                y_anchor,
                cfg.pit_crane_h,
                cfg.pit_crane_boom,
                0.94,
                0.098,
                true,
                pt.seed,
                conc_s,
                ruin_s,
                steel_s,
                tech_s,
                glass_s,
                cable_s,
                rust_s,
                beacon_s,
                lamp_s,
            );
        }
    }

    if (cfg.pit_crane_enable) {
        const sec_pos = Vec2{ .x = 45.5, .y = 76.5 };
        const sec_y = T.floor(sec_pos) + (if (T.wall(sec_pos) < 0.0) @as(f32, 1.60) else @as(f32, 0.45));
        try buildTowerCrane(
            m,
            sec_pos,
            .{ .x = 0.78, .y = 0.62 },
            sec_y,
            @max(5.8, cfg.pit_crane_h * 0.74),
            @max(6.0, cfg.pit_crane_boom * 0.76),
            0.76,
            0.082,
            true,
            cfg.seed + 523,
            conc_s,
            ruin_s,
            steel_s,
            tech_s,
            glass_s,
            cable_s,
            rust_s,
            beacon_s,
            lamp_s,
        );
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

fn buildPitCatwalkGantry(
    m: *CadMesh,
    anchor_sim: Vec2,
    aim_sim: Vec2,
    deck_y: f32,
    conc_s: Surf,
    steel_s: Surf,
    tech_s: Surf,
    lamp_s: Surf,
) !void {
    const dir = Vec2.init(aim_sim.x - anchor_sim.x, aim_sim.y - anchor_sim.y).norm();
    const yaw = std.math.atan2(dir.y, dir.x);
    const wpos = chunker.simToWorld(anchor_sim, deck_y);
    const vs = m.verts.items.len;

    try m.addBoxBeveled(Vec3.init(-0.45, -0.35, 0), Vec3.init(0.55, 0.72, 1.05), 0.05, conc_s, conc_s);
    for ([_]f32{ -0.68, 0.68 }) |bz| {
        try ops.addIBeam(m, Vec3.init(-0.55, -0.14, bz), Vec3.init(1.65, -0.14, bz), 0.14, 0.20, 0.03, Vec3.init(0, 1, 0), steel_s);
        try ops.addBeam(m, Vec3.init(-0.15, -1.05, bz), Vec3.init(1.38, -0.20, bz), 0.09, 0.09, Vec3.init(0, 1, 0), steel_s);
        for ([_]f32{ 0.0, 0.80, 1.60 }) |px| {
            try m.addBox(Vec3.init(px, 0.44, bz * 1.12), Vec3.init(0.035, 0.42, 0.035), steel_s, steel_s);
        }
        try ops.addBeam(m, Vec3.init(-0.08, 0.84, bz * 1.12), Vec3.init(1.64, 0.84, bz * 1.12), 0.04, 0.04, Vec3.init(0, 1, 0), steel_s);
        try ops.addBeam(m, Vec3.init(-0.08, 0.44, bz * 1.12), Vec3.init(1.64, 0.44, bz * 1.12), 0.025, 0.025, Vec3.init(0, 1, 0), steel_s);
    }
    try ops.addBeam(m, Vec3.init(1.62, 0.84, -0.78), Vec3.init(1.62, 0.84, 0.78), 0.04, 0.04, Vec3.init(0, 1, 0), steel_s);
    try m.addBoxBeveled(Vec3.init(0.60, 0.0, 0), Vec3.init(1.06, 0.055, 0.80), 0.015, tech_s, tech_s);
    try m.addBox(Vec3.init(1.56, -0.10, 0), Vec3.init(0.04, 0.04, 0.56), lamp_s, lamp_s);

    m.transformRange(vs, wpos, yaw);
}

fn buildSpotlightPylon(
    m: *CadMesh,
    sim_pos: Vec2,
    aim_sim: Vec2,
    conc_s: Surf,
    steel_s: Surf,
    tech_s: Surf,
    lumen_s: Surf,
) !void {
    const base_y = T.floor(sim_pos) + (if (T.wall(sim_pos) < 0.0) @as(f32, 0.95) else @as(f32, 0.0));
    const to_pit = Vec2.init(aim_sim.x - sim_pos.x, aim_sim.y - sim_pos.y).norm();
    const yaw = std.math.atan2(to_pit.y, to_pit.x);

    const vs = m.verts.items.len;
    try m.addBoxBeveled(Vec3.init(0, -0.35, 0), Vec3.init(0.46, 0.95, 0.46), 0.04, conc_s, conc_s);
    try ops.addBeam(m, Vec3.init(-0.14, 0.48, -0.20), Vec3.init(0.72, 2.78, -0.14), 0.10, 0.10, Vec3.init(0, 1, 0), steel_s);
    try ops.addBeam(m, Vec3.init(-0.14, 0.48, 0.20), Vec3.init(0.72, 2.78, 0.14), 0.10, 0.10, Vec3.init(0, 1, 0), steel_s);
    try ops.addBeam(m, Vec3.init(0.28, 1.62, -0.18), Vec3.init(0.28, 1.62, 0.18), 0.08, 0.08, Vec3.init(0, 1, 0), steel_s);
    try m.addBoxBeveled(Vec3.init(0.82, 2.86, 0), Vec3.init(0.24, 0.18, 0.34), 0.03, tech_s, steel_s);
    try m.addBox(Vec3.init(1.06, 2.80, -0.14), Vec3.init(0.04, 0.09, 0.10), lumen_s, lumen_s);
    try m.addBox(Vec3.init(1.06, 2.80, 0.14), Vec3.init(0.04, 0.09, 0.10), lumen_s, lumen_s);
    m.transformRange(vs, chunker.simToWorld(sim_pos, base_y), yaw);
}

fn buildTowerCrane(
    m: *CadMesh,
    sim_pos: Vec2,
    boom_dir_sim: Vec2,
    y_anchor: f32,
    mast_h: f32,
    boom_len: f32,
    mast_w: f32,
    chord_t: f32,
    has_cab: bool,
    seed: u32,
    conc_s: Surf,
    ruin_s: Surf,
    steel_s: Surf,
    tech_s: Surf,
    glass_s: Surf,
    cable_s: Surf,
    rust_s: Surf,
    beacon_s: Surf,
    lamp_s: Surf,
) !void {
    const base_w = chunker.simToWorld(sim_pos, y_anchor);
    const top_w = base_w.add(Vec3.init(0, mast_h, 0));
    const bdir = Vec3.init(boom_dir_sim.x, 0, -boom_dir_sim.y).norm();
    const side_dir = Vec3.init(0, 1, 0).cross(bdir).norm();
    const boom_tip = top_w.add(bdir.mul(boom_len)).add(Vec3.init(0, 0.38, 0));
    const counter_len = boom_len * 0.38;
    const counter_tip = top_w.sub(bdir.mul(counter_len));
    const apex_w = top_w.add(Vec3.init(0, 2.05, 0));
    const cab_yaw = std.math.atan2(boom_dir_sim.y, boom_dir_sim.x);

    try m.addBoxBeveled(base_w.sub(Vec3.init(0, 0.95, 0)), Vec3.init(1.26, 1.15, 1.26), 0.07, conc_s, conc_s);
    try m.addBoxBeveled(base_w.add(Vec3.init(0, 0.10, 0)), Vec3.init(0.78, 0.16, 0.78), 0.04, tech_s, steel_s);
    const hm = mast_w * 0.5;
    for ([_]f32{ -1.0, 1.0 }) |sx| for ([_]f32{ -1.0, 1.0 }) |sz| {
        const foot = base_w.add(Vec3.init(sx * 1.08, 0.18, sz * 1.08));
        const knee = base_w.add(Vec3.init(sx * hm, 1.25, sz * hm));
        try ops.addBeam(m, foot, knee, 0.09, 0.09, Vec3.init(0, 1, 0), steel_s);
    };
    try addRubblePileAtY(m, sim_pos, y_anchor - 0.10, 1.85, 6, seed, ruin_s);

    const mast_bays: usize = @max(6, @as(usize, @intFromFloat(@round(mast_h / 0.85))));
    try ops.addTruss(m, base_w, top_w, mast_w, mast_w, chord_t, mast_bays, steel_s);
    const lad_off = side_dir.mul(hm + 0.16);
    try ops.addBeam(m, base_w.add(lad_off), top_w.add(lad_off), 0.04, 0.04, bdir, steel_s);

    try ops.addCylinder(m, .{ .x = top_w.x, .y = top_w.z }, top_w.y - 0.42, top_w.y - 0.08, hm * 1.32, hm * 1.26, 12, 0.04, tech_s, steel_s);
    if (has_cab) {
        const cab_pos = top_w.add(side_dir.mul(hm + 0.56)).add(bdir.mul(0.54)).sub(Vec3.init(0, 0.24, 0));
        const vc = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(0, -0.34, 0), Vec3.init(0.68, 0.18, 0.54), 0.03, tech_s, steel_s);
        try m.addBoxBeveled(Vec3.init(0, 0.42, 0), Vec3.init(0.72, 0.09, 0.56), 0.025, conc_s, steel_s);
        try m.addBox(Vec3.init(0.06, 0.06, 0), Vec3.init(0.58, 0.28, 0.48), glass_s, glass_s);
        for ([_]f32{ -0.58, 0.62 }) |mx| for ([_]f32{ -0.49, 0.49 }) |mz| {
            try m.addBox(Vec3.init(mx, 0.06, mz), Vec3.init(0.04, 0.30, 0.04), steel_s, steel_s);
        };
        try m.addBox(Vec3.init(0.68, -0.32, 0), Vec3.init(0.05, 0.07, 0.22), lamp_s, lamp_s);
        m.transformRange(vc, cab_pos, cab_yaw);
    }

    const jib_bays: usize = @max(8, @as(usize, @intFromFloat(@round(boom_len / 0.72))));
    try ops.addTruss(m, top_w, boom_tip, mast_w * 0.74, mast_w * 0.80, chord_t * 0.80, jib_bays, steel_s);
    try ops.addTruss(m, counter_tip, top_w, mast_w * 0.72, mast_w * 0.64, chord_t * 0.78, 5, steel_s);
    try m.addBoxBeveled(boom_tip, Vec3.init(0.32, 0.28, 0.28), 0.03, rust_s, steel_s);
    try m.addBox(boom_tip.add(Vec3.init(0, 0.34, 0)), Vec3.init(0.08, 0.10, 0.08), beacon_s, beacon_s);

    const vw_rack = m.verts.items.len;
    try m.addBoxBeveled(Vec3.init(0.0, -0.58, 0), Vec3.init(0.92, 0.07, 0.76), 0.02, steel_s, steel_s);
    try m.addBoxBeveled(Vec3.init(-0.92, 0.0, 0), Vec3.init(0.06, 0.60, 0.74), 0.02, rust_s, steel_s);
    for (0..4) |wi| {
        const ox = -0.66 + @as(f32, @floatFromInt(wi)) * 0.44;
        try m.addBoxBeveled(Vec3.init(ox, 0.02, 0), Vec3.init(0.17, 0.56, 0.68), 0.035, conc_s, conc_s);
        try m.addBox(Vec3.init(ox, 0.62, 0), Vec3.init(0.06, 0.06, 0.24), steel_s, steel_s);
    }
    m.transformRange(vw_rack, counter_tip.add(bdir.mul(1.02)).sub(Vec3.init(0, 0.06, 0)), cab_yaw);

    const cat_off = [4]Vec3{
        bdir.mul(-hm * 0.85).sub(side_dir.mul(hm * 0.85)),
        bdir.mul(hm * 0.85).sub(side_dir.mul(hm * 0.85)),
        bdir.mul(hm * 0.85).add(side_dir.mul(hm * 0.85)),
        bdir.mul(-hm * 0.85).add(side_dir.mul(hm * 0.85)),
    };
    const apex_cap = apex_w.add(Vec3.init(0, 0.14, 0));
    for (0..4) |ci| {
        const co = cat_off[ci];
        const co_next = cat_off[(ci + 1) % 4];
        try ops.addBeam(m, top_w.add(co), apex_w, chord_t * 0.85, chord_t * 0.85, bdir, steel_s);
        const m0 = top_w.add(co.mul(0.5)).add(Vec3.init(0, 1.02, 0));
        const m1 = top_w.add(co_next.mul(0.5)).add(Vec3.init(0, 1.02, 0));
        try ops.addBeam(m, m0, m1, chord_t * 0.58, chord_t * 0.58, Vec3.init(0, 1, 0), steel_s);
    }
    try m.addBoxBeveled(apex_cap, Vec3.init(0.24, 0.16, 0.24), 0.03, tech_s, steel_s);
    try ops.addBeam(m, apex_cap.add(Vec3.init(0, 0.16, 0)), apex_cap.add(Vec3.init(0, 0.52, 0)), 0.05, 0.05, bdir, steel_s);
    try m.addBox(apex_cap.add(Vec3.init(0, 0.58, 0)), Vec3.init(0.11, 0.13, 0.11), beacon_s, beacon_s);

    const jib_mid = top_w.add(bdir.mul(boom_len * 0.52)).add(Vec3.init(0, 0.48, 0));
    const jib_far = top_w.add(bdir.mul(boom_len * 0.90)).add(Vec3.init(0, 0.66, 0));
    const stay_off = side_dir.mul(mast_w * 0.32);
    try ops.addCable(m, apex_w.add(stay_off), jib_far.add(stay_off), 0.07, 0.032, 6, cable_s);
    try ops.addCable(m, apex_w.sub(stay_off), jib_far.sub(stay_off), 0.07, 0.032, 6, cable_s);
    try ops.addCable(m, apex_w, jib_mid, 0.04, 0.028, 5, cable_s);
    try ops.addCable(m, apex_w.add(stay_off), counter_tip.add(stay_off).add(Vec3.init(0, 0.28, 0)), 0.04, 0.032, 5, cable_s);
    try ops.addCable(m, apex_w.sub(stay_off), counter_tip.sub(stay_off).add(Vec3.init(0, 0.28, 0)), 0.04, 0.032, 5, cable_s);

    const trolley_p = top_w.add(bdir.mul(boom_len * 0.66)).sub(Vec3.init(0, mast_w * 0.36, 0));
    const vt = m.verts.items.len;
    try m.addBoxBeveled(Vec3.init(0, 0, 0), Vec3.init(0.46, 0.16, 0.42), 0.03, tech_s, steel_s);
    m.transformRange(vt, trolley_p, cab_yaw);

    const drop_h: f32 = @min(4.2, mast_h * 0.50);
    const rope_off = side_dir.mul(0.11);
    const hook_p = trolley_p.sub(Vec3.init(0, drop_h, 0));
    try ops.addBeam(m, trolley_p.add(rope_off), hook_p.add(rope_off), 0.026, 0.026, bdir, cable_s);
    try ops.addBeam(m, trolley_p.sub(rope_off), hook_p.sub(rope_off), 0.026, 0.026, bdir, cable_s);
    const vh = m.verts.items.len;
    try m.addBoxBeveled(Vec3.init(0, 0, 0), Vec3.init(0.24, 0.24, 0.16), 0.03, rust_s, steel_s);
    try m.addBoxBeveled(Vec3.init(0, -0.34, 0), Vec3.init(0.08, 0.16, 0.08), 0.02, steel_s, steel_s);
    try m.addBoxBeveled(Vec3.init(0.12, -0.46, 0), Vec3.init(0.14, 0.06, 0.07), 0.02, steel_s, steel_s);
    m.transformRange(vh, hook_p, cab_yaw);
}

fn addWeldedRebarGrid(
    m: *CadMesh,
    origin: Vec3,
    out_dir: Vec3,
    width_dir: Vec3,
    reach: f32,
    height: f32,
    thickness: f32,
    seed: u32,
    steel_s: Surf,
) !void {
    const fwd = out_dir.norm();
    const wid = width_dir.norm();
    for ([_]f32{ -0.5, 0.5 }) |layer_sgn| {
        const l_off = wid.mul(layer_sgn * thickness);
        const l_seed = seed + @as(u32, if (layer_sgn > 0) 71 else 19);
        for (0..6) |hi| {
            const fh = (@as(f32, @floatFromInt(hi)) / 5.0 - 0.5) * height;
            const h1 = hash1(@as(f32, @floatFromInt(hi)) * 2.3, 0.9, l_seed);
            const h2 = hash1(@as(f32, @floatFromInt(hi)) * 4.7, 3.3, l_seed + 11);
            const bar_len = reach * (0.52 + 0.48 * h1);
            const p0 = origin.add(l_off).add(Vec3.init(0, fh, 0)).add(wid.mul((h2 - 0.5) * 0.12));
            const p1 = p0.add(fwd.mul(bar_len * 0.62));
            const p2 = p1.add(fwd.mul(bar_len * 0.38)).add(Vec3.init(0, (h1 - 0.62) * 0.30, 0)).add(wid.mul((h2 - 0.5) * 0.16));
            try ops.addBeam(m, p0, p1, 0.028, 0.028, Vec3.init(0, 1, 0), steel_s);
            try ops.addBeam(m, p1, p2, 0.024, 0.024, Vec3.init(0, 1, 0), steel_s);
        }
        for (0..4) |vi| {
            const frac = 0.18 + @as(f32, @floatFromInt(vi)) * 0.21;
            const h3 = hash1(@as(f32, @floatFromInt(vi)) * 6.1, 2.7, l_seed + 23);
            const base = origin.add(l_off).add(fwd.mul(reach * frac));
            const bot = base.sub(Vec3.init(0, height * (0.44 + 0.18 * h3), 0));
            const top = base.add(Vec3.init(0, height * (0.48 + 0.22 * (1.0 - h3)), 0)).add(fwd.mul((h3 - 0.5) * 0.18));
            try ops.addBeam(m, bot, top, 0.024, 0.024, wid, steel_s);
        }
    }
    for (0..3) |ti| {
        const fh = (@as(f32, @floatFromInt(ti)) - 1.0) * (height * 0.34);
        const mid = origin.add(fwd.mul(reach * 0.36)).add(Vec3.init(0, fh, 0));
        try ops.addBeam(m, mid.sub(wid.mul(thickness * 0.55)), mid.add(wid.mul(thickness * 0.55)), 0.024, 0.024, Vec3.init(0, 1, 0), steel_s);
    }
}

fn addRubblePile(m: *CadMesh, center_sim: Vec2, radius: f32, count: usize, seed: u32, ruin_s: Surf) !void {
    for (0..count) |ri| {
        const fi: f32 = @floatFromInt(ri);
        const a = hash1(fi * 4.3, 1.1, seed) * std.math.tau;
        const d = (0.30 + 0.70 * hash1(fi * 2.9, 5.7, seed + 17)) * radius;
        const sp = Vec2{ .x = center_sim.x + @cos(a) * d, .y = center_sim.y + @sin(a) * d };
        const fy = T.floor(sp);
        const sx = 0.28 + 0.42 * hash1(fi * 7.1, 2.3, seed + 31);
        const sy = 0.16 + 0.26 * hash1(fi * 3.7, 9.1, seed + 47);
        const sz = 0.26 + 0.38 * hash1(fi * 8.9, 4.9, seed + 61);
        const vs = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(0, sy * 0.62, 0), Vec3.init(sx, sy, sz), 0.035, ruin_s, ruin_s);
        m.transformRange(vs, chunker.simToWorld(sp, fy), a);
    }
}

fn addRubblePileAtY(m: *CadMesh, center_sim: Vec2, y_ref: f32, radius: f32, count: usize, seed: u32, ruin_s: Surf) !void {
    for (0..count) |ri| {
        const fi: f32 = @floatFromInt(ri);
        const a = hash1(fi * 4.7, 2.1, seed) * std.math.tau;
        const d = (0.62 + 0.38 * hash1(fi * 3.1, 6.3, seed + 19)) * radius;
        const sp = Vec2{ .x = center_sim.x + @cos(a) * d, .y = center_sim.y + @sin(a) * d };
        const sx = 0.24 + 0.34 * hash1(fi * 6.7, 1.9, seed + 37);
        const sy = 0.14 + 0.22 * hash1(fi * 4.1, 8.3, seed + 53);
        const sz = 0.22 + 0.32 * hash1(fi * 9.3, 3.7, seed + 67);
        const vs = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(0, sy * 0.55, 0), Vec3.init(sx, sy, sz), 0.03, ruin_s, ruin_s);
        m.transformRange(vs, chunker.simToWorld(sp, y_ref), a);
    }
}
