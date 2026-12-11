const std = @import("std");
const math = @import("math");
const T = @import("../sim/terrain.zig");
const map = @import("../sim/map.zig");
const params = @import("params.zig");
const mesh_mod = @import("mesh.zig");
const ops = @import("ops.zig");
const contour = @import("contour.zig");
const chunker = @import("chunker.zig");

const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;
const ChunkGrid = chunker.ChunkGrid;

pub fn buildAll(gpa: std.mem.Allocator, grid: *ChunkGrid, cfg: params.MapArch) !void {
    var tmp = CadMesh.init(gpa);
    defer tmp.deinit();

    try buildTerraces(&tmp, 0, cfg);
    try buildTerraces(&tmp, 1, cfg);
    try buildBlueCloister(&tmp, cfg);
    try buildRedCitadel(&tmp, cfg);

    try grid.scatterMesh(&tmp);
}

fn addSimArcRing(
    m: *CadMesh,
    center_sim: Vec2,
    r_in: f32,
    r_out: f32,
    a_sim_lo: f32,
    a_sim_hi: f32,
    y_bot: f32,
    y_top: f32,
    segs: usize,
    side: Surf,
    top: Surf,
) !void {
    if (a_sim_hi <= a_sim_lo + 1e-4 or r_out <= r_in + 1e-4 or y_top <= y_bot + 1e-4) return;
    try ops.addArcRing(m, chunker.simToXZ(center_sim), r_in, r_out, -a_sim_hi, -a_sim_lo, y_bot, y_top, segs, side, top);
}

fn terraceClear(core_sim: Vec2, team: u8, r_in: f32, r_out: f32, ang: f32) bool {
    const ca = @cos(ang);
    const sa = @sin(ang);
    const samples = [3]f32{ r_in + 0.12, (r_in + r_out) * 0.5, r_out - 0.12 };
    for (samples) |rs| {
        const pt = Vec2.init(core_sim.x + ca * rs, core_sim.y + sa * rs);
        if (T.wall(pt) < 0.85 or T.pave(pt) < 0.42) return false;
        if (nearBuilding(pt, team)) return false;
    }
    return true;
}

fn addClippedArcTier(
    m: *CadMesh,
    core_sim: Vec2,
    team: u8,
    r_in: f32,
    r_out: f32,
    a_lo: f32,
    a_hi: f32,
    min_arc: f32,
    h_above: f32,
    side: Surf,
    top: Surf,
    seam_surf: ?Surf,
    cove_surf: ?Surf,
) !void {
    if (a_hi <= a_lo + min_arc) return;
    const r_mid = (r_in + r_out) * 0.5;
    const span_ang = a_hi - a_lo;
    const steps: usize = @max(4, @as(usize, @intFromFloat(@ceil(span_ang * r_mid / 0.72))));
    const da = span_ang / @as(f32, @floatFromInt(steps));

    var run_start: ?usize = null;
    for (0..steps + 1) |si| {
        const ok = if (si < steps) blk: {
            const am = a_lo + (@as(f32, @floatFromInt(si)) + 0.5) * da;
            break :blk terraceClear(core_sim, team, r_in, r_out, am);
        } else false;

        if (ok and run_start == null) {
            run_start = si;
        } else if (!ok and run_start != null) {
            const s0 = run_start.?;
            run_start = null;
            if (si > s0) {
                const seg_lo = a_lo + @as(f32, @floatFromInt(s0)) * da;
                const seg_hi = a_lo + @as(f32, @floatFromInt(si)) * da;
                if (seg_hi - seg_lo < min_arc) continue;
                const seg_mid = (seg_lo + seg_hi) * 0.5;
                const fy = T.floor(Vec2.init(core_sim.x + @cos(seg_mid) * r_mid, core_sim.y + @sin(seg_mid) * r_mid));
                const n_arc: usize = @max(3, si - s0);
                try addSimArcRing(m, core_sim, r_in, r_out, seg_lo, seg_hi, fy - 0.14, fy + h_above, n_arc, side, top);
                if (seam_surf) |ss| {
                    try addSimArcRing(m, core_sim, r_out, r_out + 0.11, seg_lo, seg_hi, fy - 0.10, fy + 0.032, n_arc, ss, ss);
                }
                if (cove_surf) |cs| {
                    try addSimArcRing(m, core_sim, r_out + 0.004, r_out + 0.056, seg_lo + 0.01, seg_hi - 0.01, fy + @max(0.05, h_above * 0.42), fy + @max(0.095, h_above * 0.64), n_arc, cs, cs);
                }
            }
        }
    }
}

fn buildTerraces(m: *CadMesh, team: u8, cfg: params.MapArch) !void {
    const core_sim = map.forTeam(map.core, team).mul(1.0 / map.unit_per_m);
    const fnt_sim = map.forTeam(map.fountain, team).mul(1.0 / map.unit_per_m);
    const core_y = T.floor(core_sim);

    const riser_clay: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 2.4, .ao = 0.96 };
    const curb_clay: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 2.6, .ao = 0.97 };
    const deck_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 5.5, .ao = 1.00 };
    const stair_tread: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 1.8, .ao = 0.98 };
    const joint_s: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.6, .ao = 0.78 };
    const steel_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.4, .ao = 0.90 };
    const light_s: Surf = .{ .mat = if (team == 0) .lumen else .ms_crimson, .band = null, .ao = 1.0 };

    var lane_angs: [3]f32 = undefined;
    for (map.barracks, 0..) |bp_u, bi| {
        const bp = map.forTeam(bp_u, team).mul(1.0 / map.unit_per_m);
        lane_angs[bi] = std.math.atan2(bp.y - core_sim.y, bp.x - core_sim.x);
    }
    const ang_mid = lane_angs[1];
    const rel_a = wrapPi(lane_angs[0] - ang_mid);
    const rel_b = wrapPi(lane_angs[2] - ang_mid);
    const d_hi = @max(rel_a, rel_b);
    const d_lo = @min(rel_a, rel_b);
    const fnt_ang = std.math.atan2(fnt_sim.y - core_sim.y, fnt_sim.x - core_sim.x);

    const r_in0 = cfg.terrace_r_inner;
    const r_out_max = cfg.terrace_r_outer;
    const h_base = @max(cfg.terrace_curb_h, 0.12);

    const Wedge = struct { lo: f32, hi: f32 };
    const lane_gap: f32 = 0.205;
    const inner_wedges = [2]Wedge{
        .{ .lo = ang_mid + lane_gap, .hi = ang_mid + d_hi - lane_gap },
        .{ .lo = ang_mid + d_lo + lane_gap, .hi = ang_mid - lane_gap },
    };

    const h_scale = h_base / 0.14;
    const BandSpec = struct { r0: f32, r1: f32, h: f32, use_blade: bool, has_cove: bool };
    const tiers = [_]BandSpec{
        .{ .r0 = r_in0, .r1 = r_in0 + 2.05, .h = 0.32 * h_scale, .use_blade = true, .has_cove = true },
        .{ .r0 = r_in0 + 4.42, .r1 = r_in0 + 6.82, .h = 0.185 * h_scale, .use_blade = true, .has_cove = false },
        .{ .r0 = r_in0 + 6.94, .r1 = r_in0 + 9.14, .h = 0.155 * h_scale, .use_blade = false, .has_cove = false },
        .{ .r0 = r_in0 + 11.42, .r1 = r_in0 + 13.72, .h = 0.078 * h_scale, .use_blade = false, .has_cove = false },
        .{ .r0 = r_in0 + 13.84, .r1 = @min(r_out_max, r_in0 + 16.14), .h = 0.052 * h_scale, .use_blade = false, .has_cove = false },
    };

    for (tiers) |tr| {
        const side_s = if (tr.use_blade) riser_clay else curb_clay;
        for (inner_wedges) |wg| {
            try addClippedArcTier(
                m,
                core_sim,
                team,
                tr.r0,
                tr.r1,
                wg.lo,
                wg.hi,
                0.13,
                tr.h,
                side_s,
                deck_top,
                joint_s,
                if (tr.has_cove) light_s else null,
            );
        }
    }

    const StairFlight = struct { r_start: f32, r_end: f32, h_hi: f32, h_lo: f32, steps: usize };
    const flights = [_]StairFlight{
        .{ .r_start = r_in0 + 2.08, .r_end = r_in0 + 4.38, .h_hi = 0.295 * h_scale, .h_lo = 0.185 * h_scale, .steps = 5 },
        .{ .r_start = r_in0 + 9.18, .r_end = r_in0 + 11.38, .h_hi = 0.142 * h_scale, .h_lo = 0.078 * h_scale, .steps = 5 },
    };
    for (flights) |fl| {
        const dr = (fl.r_end - fl.r_start) / @as(f32, @floatFromInt(fl.steps));
        for (0..fl.steps) |st| {
            const ft = @as(f32, @floatFromInt(st)) / @as(f32, @floatFromInt(fl.steps - 1));
            const sr0 = fl.r_start + @as(f32, @floatFromInt(st)) * dr;
            const sr1 = sr0 + dr + 0.015;
            const sh = fl.h_hi + (fl.h_lo - fl.h_hi) * ft;
            for (inner_wedges) |wg| {
                try addClippedArcTier(
                    m,
                    core_sim,
                    team,
                    sr0,
                    sr1,
                    wg.lo,
                    wg.hi,
                    0.15,
                    sh,
                    curb_clay,
                    stair_tread,
                    null,
                    null,
                );
            }
        }
    }

    const curb_w: f32 = 0.50;
    const cheek_rays = [4]struct { ang: f32, lane_sgn: f32 }{
        .{ .ang = inner_wedges[0].lo, .lane_sgn = -1.0 },
        .{ .ang = inner_wedges[0].hi, .lane_sgn = 1.0 },
        .{ .ang = inner_wedges[1].lo, .lane_sgn = -1.0 },
        .{ .ang = inner_wedges[1].hi, .lane_sgn = 1.0 },
    };
    for (cheek_rays) |ray| {
        const fwd = Vec2.init(@cos(ray.ang), @sin(ray.ang));
        const perp = Vec2.init(-fwd.y, fwd.x);
        const lat_off = ray.lane_sgn * (curb_w * 0.48);
        const r_a0 = r_in0;
        const r_b0 = @min(r_out_max, r_in0 + 16.14);
        const step_n: usize = 32;
        const dr = (r_b0 - r_a0) / @as(f32, @floatFromInt(step_n));
        var run_s: ?usize = null;
        for (0..step_n + 1) |si| {
            const ok = if (si < step_n) blk: {
                const rm = r_a0 + (@as(f32, @floatFromInt(si)) + 0.5) * dr;
                const pm = Vec2.init(core_sim.x + fwd.x * rm + perp.x * lat_off, core_sim.y + fwd.y * rm + perp.y * lat_off);
                break :blk (T.wall(pm) >= 0.85 and T.pave(pm) >= 0.42 and !nearBuilding(pm, team));
            } else false;
            if (ok and run_s == null) {
                run_s = si;
            } else if (!ok and run_s != null) {
                const s0 = run_s.?;
                run_s = null;
                const ra = r_a0 + @as(f32, @floatFromInt(s0)) * dr;
                const rb = r_a0 + @as(f32, @floatFromInt(si)) * dr;
                const seg_len = rb - ra;
                if (seg_len < 2.2) continue;
                const rm = (ra + rb) * 0.5;
                const pm = Vec2.init(core_sim.x + fwd.x * rm + perp.x * lat_off, core_sim.y + fwd.y * rm + perp.y * lat_off);
                const fy = T.floor(pm);
                const t_mid = std.math.clamp((rm - r_a0) / (r_b0 - r_a0), 0.0, 1.0);
                const ch = (0.34 - 0.16 * t_mid) * h_scale;
                const v0 = m.verts.items.len;
                try m.addBoxBeveled(Vec3.init(0, ch * 0.5 - 0.08, 0), Vec3.init(seg_len * 0.5, ch * 0.5 + 0.08, curb_w * 0.5), 0.04, curb_clay, deck_top);
                try m.addBox(Vec3.init(0, ch + 0.008, 0), Vec3.init(seg_len * 0.48, 0.012, 0.055), steel_s, steel_s);
                m.transformRange(v0, chunker.simToWorld(pm, fy), ray.ang);
            }
        }
    }

    const core_xz = chunker.simToXZ(core_sim);
    try ops.addArcRing(m, core_xz, 5.14, 5.72, 0, std.math.tau, core_y - 0.12, core_y + 0.08, 56, curb_clay, deck_top);

    var notches = [4]f32{ wrapPi(fnt_ang), wrapPi(lane_angs[0]), wrapPi(lane_angs[1]), wrapPi(lane_angs[2]) };
    std.mem.sort(f32, &notches, {}, std.sort.asc(f32));
    const notch_half: f32 = 0.17;
    for (0..4) |ni| {
        const a_a = notches[ni] + notch_half;
        const a_b = if (ni < 3) notches[ni + 1] - notch_half else notches[0] + std.math.tau - notch_half;
        if (a_b > a_a + 0.08) {
            const n_seg: usize = @max(6, @as(usize, @intFromFloat(@ceil((a_b - a_a) * 10.0))));
            try addSimArcRing(m, core_sim, 5.20, 5.72, a_a, a_b, core_y + 0.07, core_y + 0.21, n_seg, riser_clay, deck_top);
            for ([_]f32{ a_a, a_b }) |cap_a| {
                const cap_p = Vec2.init(core_sim.x + @cos(cap_a) * 5.46, core_sim.y + @sin(cap_a) * 5.46);
                const vs = m.verts.items.len;
                try m.addBoxBeveled(Vec3.init(0, 0.14, 0), Vec3.init(0.28, 0.08, 0.055), 0.015, steel_s, steel_s);
                m.transformRange(vs, chunker.simToWorld(cap_p, core_y), cap_a);
            }
        }
        const n_ang = notches[ni];
        try addSimArcRing(m, core_sim, 5.14, 6.02, n_ang - notch_half + 0.02, n_ang + notch_half - 0.02, core_y - 0.08, core_y + 0.055, 4, curb_clay, stair_tread);
    }

    const fnt_dir = fnt_sim.sub(core_sim).norm();
    const fnt_dist = core_sim.dist(fnt_sim);
    const r_thr_a: f32 = 5.84;
    const r_thr_b: f32 = fnt_dist - 6.66;
    if (r_thr_b > r_thr_a + 0.60) {
        const stair_w: f32 = 4.30;
        const step_run = (r_thr_b - r_thr_a) / 3.0;
        const stair_yaw = std.math.atan2(fnt_dir.y, fnt_dir.x);
        const thr_mid = core_sim.add(fnt_dir.mul((r_thr_a + r_thr_b) * 0.5));
        const thr_y = T.floor(thr_mid);
        const half_run = (r_thr_b - r_thr_a) * 0.5;
        const vs = m.verts.items.len;
        for (0..3) |sti| {
            const sf: f32 = @floatFromInt(sti);
            const sx = -half_run + (sf + 0.5) * step_run;
            const sh = (0.068 + sf * 0.044) * h_scale;
            try m.addBoxBeveled(Vec3.init(sx, sh * 0.5 - 0.06, 0), Vec3.init(step_run * 0.52, sh * 0.5 + 0.06, stair_w * 0.5), 0.025, curb_clay, stair_tread);
        }
        for ([_]f32{ -1.0, 1.0 }) |zs| {
            const cz = zs * (stair_w * 0.5 + 0.20);
            try m.addBoxBeveled(Vec3.init(0, 0.10, cz), Vec3.init(half_run + 0.04, 0.16, 0.17), 0.03, curb_clay, deck_top);
            try m.addBox(Vec3.init(0, 0.265, cz), Vec3.init(half_run - 0.02, 0.012, 0.055), steel_s, steel_s);
        }
        m.transformRange(vs, chunker.simToWorld(thr_mid, thr_y), stair_yaw);
    }
}

fn buildBlueCloister(m: *CadMesh, cfg: params.MapArch) !void {
    const fnt_sim = map.fountain.mul(1.0 / map.unit_per_m);
    const fnt_xz = chunker.simToXZ(fnt_sim);
    const base_y = T.floor(fnt_sim);
    const y0 = base_y - 0.55;
    const r = cfg.blue_cloister_r;
    const h = cfg.blue_cloister_h;

    const conc_clay: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 3.2, .ao = 0.97 };
    const conc_smooth: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 7.5, .ao = 1.00 };
    const conc_top: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 4.5, .ao = 1.00 };
    const steel_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.5, .ao = 0.92 };
    const flute_s: Surf = .{ .mat = .wood, .band = .fluted_steel, .u_scale = 1.4, .ao = 0.90 };
    const dark_s: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.5, .ao = 0.84 };
    const lumen_s: Surf = .{ .mat = .lumen, .band = null, .ao = 1.0 };

    const back_ang: f32 = std.math.pi * 0.75;
    const a0 = back_ang - 1.96;
    const a1 = back_ang + 1.96;

    try ops.addArcRing(m, fnt_xz, r - 0.80, r + 0.35, a0, a1, y0, base_y + h * 0.40, 34, conc_clay, conc_smooth);
    try ops.addArcRing(m, fnt_xz, r - 0.25, r + 1.35, a0, a1, y0, base_y + 2.65, 34, conc_clay, conc_smooth);
    try ops.addArcRing(m, fnt_xz, r + 0.62, r + 2.08, back_ang - 1.66, back_ang + 1.66, y0, base_y + h, 28, conc_clay, conc_smooth);
    try ops.addArcRing(m, fnt_xz, r + 0.44, r + 2.24, back_ang - 1.68, back_ang + 1.68, base_y + h - 0.26, base_y + h + 0.08, 28, conc_top, conc_smooth);

    try ops.addArcRing(m, fnt_xz, r - 0.34, r - 0.18, back_ang - 1.72, back_ang + 1.72, base_y + h * 0.56, base_y + h * 0.72, 28, flute_s, steel_s);
    try ops.addArcRing(m, fnt_xz, r + 0.50, r + 0.66, back_ang - 1.64, back_ang + 1.64, base_y + h * 0.76, base_y + h * 0.90, 26, flute_s, dark_s);

    try ops.addArcRing(m, fnt_xz, r - 0.84, r - 0.76, back_ang - 1.72, back_ang + 1.72, base_y + 0.14, base_y + 0.22, 28, lumen_s, lumen_s);
    try ops.addArcRing(m, fnt_xz, r - 0.30, r - 0.22, back_ang - 1.70, back_ang + 1.70, base_y + h * 0.43, base_y + h * 0.49, 28, lumen_s, lumen_s);

    const n_alcoves: usize = 7;
    for (0..n_alcoves) |ai| {
        const at = @as(f32, @floatFromInt(ai)) / @as(f32, @floatFromInt(n_alcoves - 1));
        const a_ang = (back_ang - 1.52) + 3.04 * at;
        const adir = Vec3.init(@cos(a_ang), 0, @sin(a_ang));
        const ax = fnt_xz.x + adir.x * (r - 0.24);
        const az = fnt_xz.y + adir.z * (r - 0.24);
        const va = m.verts.items.len;
        try m.addBox(Vec3.init(-0.02, base_y + h * 0.58, 0), Vec3.init(0.08, h * 0.18, 0.56), dark_s, dark_s);
        for ([_]f32{ -0.66, 0.66 }) |jz| {
            try m.addBoxBeveled(Vec3.init(-0.14, base_y + h * 0.58, jz), Vec3.init(0.18, h * 0.20, 0.15), 0.03, conc_clay, conc_top);
        }
        try m.addBoxBeveled(Vec3.init(-0.16, base_y + h * 0.77, 0), Vec3.init(0.22, 0.07, 0.84), 0.025, conc_top, steel_s);
        try m.addBox(Vec3.init(-0.12, base_y + h * 0.71, 0), Vec3.init(0.04, 0.025, 0.48), lumen_s, lumen_s);
        m.transformRange(va, Vec3.init(ax, 0, az), -a_ang);
    }

    const n_piers: usize = 9;
    for (0..n_piers) |pi| {
        const t = @as(f32, @floatFromInt(pi)) / @as(f32, @floatFromInt(n_piers - 1));
        const center_w = 1.0 - @abs(t - 0.5) * 2.0;
        const ang = (back_ang - 1.62) + 3.24 * t;
        const dir = Vec3.init(@cos(ang), 0, @sin(ang));
        const px = fnt_xz.x + dir.x * (r + 1.72);
        const pz = fnt_xz.y + dir.z * (r + 1.72);
        const ph = h * (0.94 + 0.22 * center_w);

        const v_start = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(0.05, base_y + ph * 0.5 - 0.22, 0), Vec3.init(0.78, ph * 0.5 + 0.22, 0.52), 0.06, conc_clay, conc_smooth);
        try m.addBoxBeveled(Vec3.init(0.78, base_y + ph * 0.24 - 0.15, 0), Vec3.init(0.32, ph * 0.24 + 0.15, 0.40), 0.04, conc_clay, conc_smooth);
        try m.addBoxBeveled(Vec3.init(-0.78, base_y + ph * 0.48, 0), Vec3.init(0.16, ph * 0.45, 0.38), 0.03, flute_s, steel_s);
        try m.addBoxBeveled(Vec3.init(0.02, base_y + ph + 0.05, 0), Vec3.init(0.84, 0.06, 0.56), 0.02, steel_s, steel_s);
        if (pi >= 3 and pi <= 5) {
            try m.addBox(Vec3.init(-0.92, base_y + ph * 0.50, 0), Vec3.init(0.04, ph * 0.34, 0.06), lumen_s, lumen_s);
        }
        m.transformRange(v_start, Vec3.init(px, 0, pz), -ang);
    }

    const wing_h: f32 = 2.65;
    const wing_half_h: f32 = (wing_h + 0.65) * 0.5;
    const wing_cy: f32 = wing_h - wing_half_h;
    const sw_p = Vec2{ .x = 15.50, .y = 3.475 };
    const sw_y = T.floor(sw_p);
    try m.addBoxBeveled(chunker.simToWorld(sw_p, sw_y + wing_cy), Vec3.init(2.70, wing_half_h, 1.175), 0.05, conc_clay, conc_smooth);
    try m.addBoxBeveled(chunker.simToWorld(.{ .x = 12.55, .y = 2.72 }, sw_y + wing_cy), Vec3.init(0.95, wing_half_h, 0.52), 0.04, conc_clay, conc_smooth);
    try m.addBoxBeveled(chunker.simToWorld(.{ .x = 14.80, .y = 2.18 }, sw_y + wing_cy + 0.05), Vec3.init(0.55, wing_half_h + 0.05, 0.42), 0.04, conc_clay, conc_smooth);

    const ww_p = Vec2{ .x = 3.475, .y = 15.50 };
    const ww_y = T.floor(ww_p);
    try m.addBoxBeveled(chunker.simToWorld(ww_p, ww_y + wing_cy), Vec3.init(1.175, wing_half_h, 2.70), 0.05, conc_clay, conc_smooth);
    try m.addBoxBeveled(chunker.simToWorld(.{ .x = 2.72, .y = 12.55 }, ww_y + wing_cy), Vec3.init(0.52, wing_half_h, 0.95), 0.04, conc_clay, conc_smooth);
    try m.addBoxBeveled(chunker.simToWorld(.{ .x = 2.18, .y = 14.80 }, ww_y + wing_cy + 0.05), Vec3.init(0.42, wing_half_h + 0.05, 0.55), 0.04, conc_clay, conc_smooth);

    try ops.addArcRing(m, fnt_xz, 6.00, 6.54, 0, std.math.tau, base_y - 0.12, base_y + 0.12, 56, conc_top, conc_smooth);
}

fn buildRedCitadel(m: *CadMesh, cfg: params.MapArch) !void {
    const fnt_sim = map.turned(map.fountain).mul(1.0 / map.unit_per_m);
    const fnt_xz = chunker.simToXZ(fnt_sim);
    const base_y = T.floor(fnt_sim);
    const y0 = base_y - 0.65;
    const r = cfg.red_citadel_r;
    const max_h = @max(cfg.red_citadel_h, 8.6);
    const blades: usize = @max(cfg.red_citadel_blades, 9);

    const conc_clay: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 2.8, .ao = 0.96 };
    const conc_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 6.5, .ao = 1.00 };
    const obs_flute: Surf = .{ .mat = .wood, .band = .fluted_steel, .u_scale = 1.6, .ao = 0.88 };
    const dark_s: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.6, .ao = 0.80 };
    const steel_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.4, .ao = 0.90 };
    const crim_s: Surf = .{ .mat = .ms_crimson, .band = null, .ao = 1.0 };

    const back_ang: f32 = -std.math.pi * 0.25;
    const a0 = back_ang - 1.62;
    const a1 = back_ang + 1.62;

    try ops.addArcRing(m, fnt_xz, r - 1.15, r + 2.25, a0, a1, y0, base_y + 1.18, 30, conc_clay, conc_top);
    try ops.addArcRing(m, fnt_xz, r - 0.68, r + 1.85, a0 + 0.06, a1 - 0.06, base_y + 1.10, base_y + 2.08, 28, obs_flute, dark_s);

    try ops.addArcRing(m, fnt_xz, 6.62, 6.84, a0 + 0.06, a1 - 0.06, base_y + 0.04, base_y + 0.22, 28, crim_s, crim_s);
    try ops.addArcRing(m, fnt_xz, 7.10, 7.26, a0 + 0.12, a1 - 0.12, base_y + 0.12, base_y + 0.30, 26, crim_s, crim_s);
    try ops.addArcRing(m, fnt_xz, 6.84, 7.10, a0 + 0.08, a1 - 0.08, base_y - 0.04, base_y + 0.10, 26, dark_s, dark_s);

    const n_ribs: usize = 7;
    for (0..n_ribs) |ri| {
        const rt = @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(n_ribs - 1));
        const r_ang = (a0 + 0.22) + (a1 - a0 - 0.44) * rt;
        const rdir = Vec3.init(@cos(r_ang), 0, @sin(r_ang));
        const p_in = Vec3.init(fnt_xz.x + rdir.x * 6.64, base_y + 0.08, fnt_xz.y + rdir.z * 6.64);
        const p_out = Vec3.init(fnt_xz.x + rdir.x * 7.62, base_y + 0.14, fnt_xz.y + rdir.z * 7.62);
        try ops.addBeam(m, p_in, p_out, 0.26, 0.09, Vec3.init(0, 1, 0), dark_s);
        try ops.addBeam(m, p_in.add(Vec3.init(0, 0.055, 0)), p_out.add(Vec3.init(0, 0.055, 0)), 0.13, 0.045, Vec3.init(0, 1, 0), crim_s);
    }

    for (0..blades) |bi| {
        const t = @as(f32, @floatFromInt(bi)) / @as(f32, @floatFromInt(blades - 1));
        const center_w = 1.0 - @abs(t - 0.5) * 2.0;
        const ang = (a0 + 0.12) + (a1 - a0 - 0.24) * t;
        const dir = Vec3.init(@cos(ang), 0, @sin(ang));
        const bh = 4.8 + (max_h + 0.45 - 4.8) * std.math.pow(f32, center_w, 0.76);
        const bw: f32 = (1.08 + 0.44 * center_w) * 1.28;
        const bd: f32 = (1.48 + 0.72 * center_w) * 1.18;
        const px = fnt_xz.x + dir.x * (r + 0.35 + 0.60 * center_w);
        const pz = fnt_xz.y + dir.z * (r + 0.35 + 0.60 * center_w);

        const v_start = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(0.48, base_y + 1.05, 0), Vec3.init(bd * 0.60, 1.45, bw * 0.58), 0.08, conc_clay, conc_top);
        try m.addBoxBeveled(Vec3.init(0.30, base_y + bh * 0.5 - 0.2, 0), Vec3.init(bd * 0.52, bh * 0.5 + 0.2, bw * 0.52), 0.08, conc_clay, conc_top);
        for ([_]f32{ -1.0, 1.0 }) |sz| {
            try m.addBoxBeveled(Vec3.init(-bd * 0.18, base_y + bh * 0.50, sz * bw * 0.44), Vec3.init(bd * 0.30, bh * 0.50, bw * 0.11), 0.04, conc_clay, conc_top);
        }
        try m.addBoxBeveled(Vec3.init(0.04, base_y + bh + 0.14, 0), Vec3.init(bd * 0.54, 0.22, bw * 0.56), 0.05, conc_top, conc_top);
        if (center_w > 0.38) {
            try m.addBoxBeveled(Vec3.init(0.14, base_y + bh + 0.58 * center_w, 0), Vec3.init(bd * 0.38, 0.44 * center_w, bw * 0.42), 0.05, conc_clay, conc_top);
        }
        try m.addBoxBeveled(Vec3.init(-bd * 0.30, base_y + bh * 0.48, 0), Vec3.init(0.42, bh * 0.46, bw * 0.36), 0.04, obs_flute, dark_s);
        const soff_y = base_y + bh * 0.87;
        try m.addBoxBeveled(Vec3.init(-bd * 0.48, soff_y + 0.18, 0), Vec3.init(0.60, 0.18, bw * 0.48), 0.04, dark_s, conc_top);
        try m.addBox(Vec3.init(-bd * 0.50, soff_y - 0.02, 0), Vec3.init(0.48, 0.055, bw * 0.38), crim_s, crim_s);
        const slit_z = bw * 0.24;
        try m.addBox(Vec3.init(-bd * 0.54, base_y + bh * 0.46, -slit_z), Vec3.init(0.075, bh * 0.42, 0.095), crim_s, crim_s);
        try m.addBox(Vec3.init(-bd * 0.54, base_y + bh * 0.46, slit_z), Vec3.init(0.075, bh * 0.42, 0.095), crim_s, crim_s);
        if (center_w > 0.50) {
            try m.addBox(Vec3.init(-bd * 0.58, base_y + bh * 0.48, 0), Vec3.init(0.085, bh * 0.45, 0.155), crim_s, crim_s);
            try m.addBox(Vec3.init(-bd * 0.36, base_y + bh + 0.26, 0), Vec3.init(0.24, 0.06, 0.14), crim_s, crim_s);
        }
        try m.addBoxBeveled(Vec3.init(bd * 0.72, base_y + bh * 0.32, 0), Vec3.init(0.54, bh * 0.34, bw * 0.28), 0.05, conc_clay, conc_top);
        try ops.addBeam(
            m,
            Vec3.init(bd * 1.02, base_y + 0.35, 0),
            Vec3.init(bd * 0.48, base_y + bh * 0.68, 0),
            0.24,
            0.28,
            Vec3.init(0, 1, 0),
            steel_s,
        );
        m.transformRange(v_start, Vec3.init(px, 0, pz), -ang);
    }

    try addSteppedWingWall(m, .{ .x = 135.2, .y = 146.6 }, .{ .x = 127.6, .y = 145.6 }, 2.20, 3.85, cfg.outer_wall_h + 0.15, conc_clay, conc_top, obs_flute);
    try addSteppedWingWall(m, .{ .x = 146.6, .y = 135.2 }, .{ .x = 145.6, .y = 127.6 }, 2.20, 3.85, cfg.outer_wall_h + 0.15, conc_clay, conc_top, obs_flute);

    const r_plinth = r + 0.65;
    for ([_]f32{ a0 - 0.14, a1 + 0.14 }) |p_ang| {
        const pdx = @cos(p_ang);
        const pdz = @sin(p_ang);
        const pxz = Vec2{ .x = fnt_xz.x + pdx * r_plinth, .y = fnt_xz.y + pdz * r_plinth };
        const py = T.floor(.{ .x = pxz.x, .y = -pxz.y });
        const vp = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(0, 0.35, 0), Vec3.init(1.18, 0.68, 1.24), 0.06, dark_s, dark_s);
        try m.addBoxBeveled(Vec3.init(0.08, 1.55, 0), Vec3.init(0.88, 0.92, 0.96), 0.06, conc_clay, conc_top);
        try m.addBoxBeveled(Vec3.init(0.04, 2.58, 0), Vec3.init(0.68, 0.24, 0.76), 0.04, obs_flute, steel_s);
        try m.addBox(Vec3.init(-0.82, 1.58, 0), Vec3.init(0.05, 0.72, 0.09), crim_s, crim_s);
        m.transformRange(vp, Vec3.init(pxz.x, py, pxz.y), -p_ang);
    }

    const cupolas = [3]struct { p: Vec2, r: f32, h: f32 }{
        .{ .p = .{ .x = 120.5, .y = 145.2 }, .r = 2.85, .h = 2.85 },
        .{ .p = .{ .x = 129.6, .y = 145.4 }, .r = 2.75, .h = 2.75 },
        .{ .p = .{ .x = 145.2, .y = 124.5 }, .r = 2.85, .h = 2.80 },
    };
    for (cupolas) |cp| {
        try buildBunkerCupola(m, cp.p, cp.r, cp.h, conc_clay, conc_top, dark_s, steel_s, crim_s);
    }

    try ops.addArcRing(m, fnt_xz, 6.00, 6.54, 0, std.math.tau, base_y - 0.12, base_y + 0.12, 56, conc_top, conc_top);
}

fn buildBunkerCupola(
    m: *CadMesh,
    sim_p: Vec2,
    r: f32,
    h: f32,
    conc_side: Surf,
    conc_top: Surf,
    dark_s: Surf,
    steel_s: Surf,
    accent_s: Surf,
) !void {
    const base_y = T.floor(sim_p);
    const xz = chunker.simToXZ(sim_p);

    try ops.addCylinder(m, xz, base_y - 1.15, base_y + 0.44, r * 1.32, r * 1.22, 8, 0.16, conc_side, conc_top);
    try ops.addCylinder(m, xz, base_y + 0.36, base_y + h * 0.38, r * 1.12, r * 1.04, 8, 0.14, conc_side, conc_top);
    try ops.addCylinder(m, xz, base_y + h * 0.34, base_y + h * 0.54, r * 0.90, r * 0.88, 16, 0.06, dark_s, dark_s);
    try ops.addArcRing(m, xz, r * 0.88, r * 0.93, 0, std.math.tau, base_y + h * 0.41, base_y + h * 0.48, 16, accent_s, accent_s);
    try ops.addCylinder(m, xz, base_y + h * 0.52, base_y + h * 0.78, r * 0.96, r * 0.80, 16, 0.16, conc_side, conc_top);
    try ops.addCylinder(m, xz, base_y + h * 0.76, base_y + h * 0.96, r * 0.78, r * 0.58, 16, 0.15, conc_side, conc_top);
    try ops.addCylinder(m, xz, base_y + h * 0.94, base_y + h + 0.18, r * 0.46, r * 0.36, 12, 0.06, conc_top, steel_s);

    for (0..8) |ri| {
        const rang = @as(f32, @floatFromInt(ri)) * std.math.tau / 8.0;
        const rdx = @cos(rang);
        const rdz = @sin(rang);
        const p_lo = Vec3.init(xz.x + rdx * (r * 0.94), base_y + h * 0.56, xz.y + rdz * (r * 0.94));
        const p_mid = Vec3.init(xz.x + rdx * (r * 0.76), base_y + h * 0.84, xz.y + rdz * (r * 0.76));
        const p_hi = Vec3.init(xz.x + rdx * (r * 0.40), base_y + h + 0.08, xz.y + rdz * (r * 0.40));
        try ops.addBeam(m, p_lo, p_mid, 0.15, 0.14, Vec3.init(0, 1, 0), steel_s);
        try ops.addBeam(m, p_mid, p_hi, 0.13, 0.12, Vec3.init(0, 1, 0), steel_s);
    }

    for (0..4) |ki| {
        const ang = @as(f32, @floatFromInt(ki)) * std.math.pi * 0.5 + 0.39;
        const vs = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(r * 0.98, base_y + h * 0.30, 0), Vec3.init(0.38, h * 0.36, 0.24), 0.04, conc_side, conc_top);
        m.transformRange(vs, Vec3.init(xz.x, 0, xz.y), -ang);

        const vang = ang + std.math.pi * 0.25;
        const vv = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(r * 0.98, base_y + h * 0.34, 0), Vec3.init(0.24, 0.32, 0.52), 0.03, conc_side, conc_top);
        try m.addBox(Vec3.init(r * 1.12, base_y + h * 0.32, 0), Vec3.init(0.12, 0.24, 0.40), dark_s, dark_s);
        for ([_]f32{ -0.14, 0.0, 0.14 }) |ly| {
            try m.addBox(Vec3.init(r * 1.18, base_y + h * 0.32 + ly, 0), Vec3.init(0.05, 0.032, 0.38), steel_s, steel_s);
        }
        m.transformRange(vv, Vec3.init(xz.x, 0, xz.y), -vang);
    }
}

fn addSteppedWingWall(
    m: *CadMesh,
    p0_sim: Vec2,
    p1_sim: Vec2,
    thick: f32,
    h0: f32,
    h1: f32,
    conc_side: Surf,
    conc_top: Surf,
    flute_s: Surf,
) !void {
    const d = Vec2.init(p1_sim.x - p0_sim.x, p1_sim.y - p0_sim.y);
    const len = d.len();
    if (len < 0.2) return;
    const yaw = std.math.atan2(d.y, d.x);
    const steps: usize = 3;
    for (0..steps) |si| {
        const t0 = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(steps));
        const t1 = @as(f32, @floatFromInt(si + 1)) / @as(f32, @floatFromInt(steps));
        const tm = (t0 + t1) * 0.5;
        const pm = Vec2.init(p0_sim.x + d.x * tm, p0_sim.y + d.y * tm);
        const fy = T.floor(pm);
        const seg_h = h0 + (h1 - h0) * tm;
        const seg_l = len / @as(f32, @floatFromInt(steps)) + 0.14;
        const vs = m.verts.items.len;
        try m.addBoxBeveled(Vec3.init(0, seg_h * 0.5 - 0.25, 0), Vec3.init(seg_l * 0.5, seg_h * 0.5 + 0.25, thick * 0.5), 0.06, conc_side, conc_top);
        try m.addBoxBeveled(Vec3.init(0, seg_h * 0.72, 0), Vec3.init(seg_l * 0.42, 0.22, thick * 0.52), 0.03, flute_s, flute_s);
        m.transformRange(vs, chunker.simToWorld(pm, fy), yaw);
    }
}

pub fn buildBaseGateWall(gpa: std.mem.Allocator, m: *CadMesh, loop: contour.Loop, cfg: params.MapArch) !void {
    const n = loop.pts.len;
    if (n < 3) return;
    const base_y = T.floor(loop.centroid);
    const h = cfg.base_wall_h;
    const is_red = (loop.centroid.x + loop.centroid.y) > T.size;

    const conc_side: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 4.2, .ao = 0.98 };
    const conc_curb: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 4.5, .ao = 1.00 };
    const conc_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 6.5, .ao = 1.00 };
    const flute_s: Surf = .{ .mat = .wood, .band = .fluted_steel, .u_scale = 1.6, .ao = 0.92 };
    const steel_s: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.6, .ao = 0.94 };
    const tech_s: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.6, .ao = 0.86 };
    const cove_s: Surf = .{ .mat = if (is_red) .ms_crimson else .lamp, .band = null, .ao = 1.0 };

    const xz0 = try gpa.alloc(Vec2, n);
    defer gpa.free(xz0);
    for (loop.pts, 0..) |p, i| xz0[i] = chunker.simToXZ(p);

    const v_start = m.verts.items.len;
    try ops.addExtrudePoly(gpa, m, xz0, base_y - 0.55, base_y + h * 0.66, conc_side, conc_top);
    m.applyGroundAO(v_start, base_y, 0.42, 0.80);

    const in1 = try contour.offsetLoopClean(gpa, loop.pts, 0.26);
    defer gpa.free(in1);
    if (in1.len >= 3 and contour.loopStats(in1).area > 1.0) {
        const xz1 = try gpa.alloc(Vec2, in1.len);
        defer gpa.free(xz1);
        for (in1, 0..) |p, i| xz1[i] = chunker.simToXZ(p);
        try ops.addExtrudePoly(gpa, m, xz1, base_y + h * 0.63, base_y + h * 0.79, flute_s, conc_top);

        const cap = try contour.offsetLoopClean(gpa, loop.pts, 0.05);
        defer gpa.free(cap);
        if (cap.len >= 3 and contour.loopStats(cap).area > 1.2) {
            const xz_cap = try gpa.alloc(Vec2, cap.len);
            defer gpa.free(xz_cap);
            for (cap, 0..) |p, i| xz_cap[i] = chunker.simToXZ(p);
            try ops.addExtrudePoly(gpa, m, xz_cap, base_y + h * 0.78, base_y + h, conc_curb, conc_top);

            const crown = try contour.offsetLoopClean(gpa, loop.pts, 0.36);
            defer gpa.free(crown);
            if (crown.len >= 3 and contour.loopStats(crown).area > 0.9) {
                const xz_cr = try gpa.alloc(Vec2, crown.len);
                defer gpa.free(xz_cr);
                for (crown, 0..) |p, i| xz_cr[i] = chunker.simToXZ(p);
                try ops.addExtrudePoly(gpa, m, xz_cr, base_y + h - 0.02, base_y + h + 0.14, conc_curb, conc_top);

                const roof_y = base_y + h + 0.14;
                if (T.wall(loop.centroid) < -0.55) {
                    try addGateRoofHousing(m, loop.centroid, roof_y, 0.78, tech_s, steel_s, cove_s);
                }
                var roof_acc: f32 = 3.8;
                const roof_step: f32 = 7.6;
                for (0..crown.len) |ci| {
                    const ca = crown[ci];
                    const cb = crown[(ci + 1) % crown.len];
                    const clen = ca.dist(cb);
                    if (clen < 0.2) continue;
                    const cyaw = std.math.atan2(cb.y - ca.y, cb.x - ca.x);
                    const cin = contour.leftNormal(ca, cb);
                    var sp: f32 = roof_step - roof_acc;
                    while (sp <= clen) : (sp += roof_step) {
                        const fr = sp / clen;
                        const hp = Vec2.init(ca.x + (cb.x - ca.x) * fr + cin.x * 0.32, ca.y + (cb.y - ca.y) * fr + cin.y * 0.32);
                        if (T.wall(hp) < -0.58 and hp.dist(loop.centroid) > 2.4) {
                            try addGateRoofHousing(m, hp, roof_y, cyaw, tech_s, steel_s, cove_s);
                        }
                    }
                    roof_acc = @mod(roof_acc + clen, roof_step);
                }
            }
        }
    }

    var dist_acc: f32 = 1.6;
    const pilaster_step: f32 = 3.2;
    for (0..n) |i| {
        const prev = loop.pts[(i + n - 1) % n];
        const p0 = loop.pts[i];
        const p1 = loop.pts[(i + 1) % n];
        const seg_len = p0.dist(p1);
        if (seg_len < 0.05) continue;

        const d_prev = p0.sub(prev).norm();
        const d_next = p1.sub(p0).norm();
        if (d_prev.dot(d_next) < 0.85) {
            const n0 = contour.leftNormal(prev, p0);
            const n1 = contour.leftNormal(p0, p1);
            const bis = Vec2.init(n0.x + n1.x, n0.y + n1.y).norm();
            const p_pylon = Vec2.init(p0.x + bis.x * 0.62, p0.y + bis.y * 0.62);
            if (T.wall(p_pylon) < -0.44) {
                const pyaw = std.math.atan2(bis.y, bis.x);
                const vp = m.verts.items.len;
                try m.addBoxBeveled(Vec3.init(0, h * 0.55 - 0.14, 0), Vec3.init(0.40, h * 0.55 + 0.14, 0.40), 0.05, conc_side, conc_top);
                try m.addBoxBeveled(Vec3.init(0, h + 0.18, 0), Vec3.init(0.44, 0.10, 0.44), 0.03, conc_curb, conc_top);
                try m.addBox(Vec3.init(-0.41, h * 0.56, 0), Vec3.init(0.03, h * 0.34, 0.07), cove_s, cove_s);
                m.transformRange(vp, chunker.simToWorld(p_pylon, base_y), pyaw);
            }
        }

        const w0 = chunker.simToWorld(p0, base_y + h * 0.77);
        const w1 = chunker.simToWorld(p1, base_y + h * 0.77);
        try ops.addBeam(m, w0, w1, 0.065, 0.045, Vec3.init(0, 1, 0), cove_s);

        const n_in = contour.leftNormal(p0, p1);
        const n_out = Vec2.init(-n_in.x, -n_in.y);
        const edge_yaw = std.math.atan2(p1.y - p0.y, p1.x - p0.x);

        var s_pos: f32 = pilaster_step - dist_acc;
        while (s_pos <= seg_len) : (s_pos += pilaster_step) {
            const frac = s_pos / seg_len;
            const pp = Vec2.init(
                p0.x + (p1.x - p0.x) * frac + n_out.x * 0.04,
                p0.y + (p1.y - p0.y) * frac + n_out.y * 0.04,
            );
            const vs = m.verts.items.len;
            try m.addBoxBeveled(Vec3.init(0, h * 0.48 - 0.12, 0), Vec3.init(0.22, h * 0.48 + 0.12, 0.24), 0.035, conc_side, conc_top);
            try m.addBoxBeveled(Vec3.init(0, h * 0.88, 0), Vec3.init(0.24, 0.08, 0.27), 0.02, conc_curb, conc_top);
            m.transformRange(vs, chunker.simToWorld(pp, base_y), edge_yaw);
        }
        dist_acc = @mod(dist_acc + seg_len, pilaster_step);
    }
}

fn addGateRoofHousing(m: *CadMesh, sim_p: Vec2, roof_y: f32, yaw: f32, tech_s: Surf, steel_s: Surf, cove_s: Surf) !void {
    const vs = m.verts.items.len;
    try m.addBoxBeveled(Vec3.init(0, 0.16, 0), Vec3.init(0.42, 0.17, 0.28), 0.03, tech_s, steel_s);
    for ([_]f32{ -0.22, 0.0, 0.22 }) |lx| {
        try m.addBox(Vec3.init(lx, 0.34, 0), Vec3.init(0.045, 0.025, 0.22), steel_s, steel_s);
    }
    try ops.addBeam(m, Vec3.init(0.26, 0.32, 0.16), Vec3.init(0.26, 0.78, 0.16), 0.04, 0.04, Vec3.init(1, 0, 0), steel_s);
    try m.addBox(Vec3.init(0.26, 0.80, 0.16), Vec3.init(0.055, 0.055, 0.055), cove_s, cove_s);
    m.transformRange(vs, chunker.simToWorld(sim_p, roof_y), yaw);
}

fn nearBuilding(p: Vec2, team: u8) bool {
    const core = map.forTeam(map.core, team).mul(1.0 / map.unit_per_m);
    if (p.dist(core) < 6.15) return true;
    const fnt = map.forTeam(map.fountain, team).mul(1.0 / map.unit_per_m);
    if (p.dist(fnt) < 6.75) return true;
    const merch = map.forTeam(map.fountain.add(.{ .x = 60, .y = 740 }), team).mul(1.0 / map.unit_per_m);
    if (p.dist(merch) < 2.45) return true;
    for (map.towers) |t| {
        const tp = map.forTeam(t.p, team).mul(1.0 / map.unit_per_m);
        if (p.dist(tp) < 2.45) return true;
    }
    for (map.barracks) |b| {
        const bp = map.forTeam(b, team).mul(1.0 / map.unit_per_m);
        if (p.dist(bp) < 3.05) return true;
    }
    return false;
}

fn wrapPi(a: f32) f32 {
    var x = a;
    while (x > std.math.pi) x -= std.math.tau;
    while (x < -std.math.pi) x += std.math.tau;
    return x;
}
