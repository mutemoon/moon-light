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
const v3 = ops.v3;
const sim3 = ops.simP3;
const bm = ops.bm;
const ibm = ops.ibm;
const srf = mesh_mod.sf;

const um = 1.0 / map.unit_per_m;
const s_riser_clay = srf(.clay, .concrete_curb, 2.4, 0.96);
const s_curb_clay = srf(.clay, .concrete_curb, 2.6, 0.97);
const s_deck_top = srf(.clay, .concrete_panel, 5.5, 1.00);
const s_stair_tread = srf(.clay, .concrete_curb, 1.8, 0.98);
const s_joint = srf(.lacquer, .tech_panel, 1.6, 0.78);
const s_steel = srf(.hemp, .structural_steel, 1.4, 0.90);
const s_steel_b = srf(.hemp, .structural_steel, 1.5, 0.92);
const s_steel_g = srf(.hemp, .structural_steel, 1.6, 0.94);
const s_conc_b = srf(.clay, .concrete_panel, 3.2, 0.97);
const s_conc_sm = srf(.clay, .concrete_panel, 7.5, 1.00);
const s_conc_curb45 = srf(.clay, .concrete_curb, 4.5, 1.00);
const s_conc_r = srf(.clay, .concrete_panel, 2.8, 0.96);
const s_conc_65 = srf(.clay, .concrete_panel, 6.5, 1.00);
const s_conc_g = srf(.clay, .concrete_panel, 4.2, 0.98);
const s_flute_b = srf(.wood, .fluted_steel, 1.4, 0.90);
const s_flute_r = srf(.wood, .fluted_steel, 1.6, 0.88);
const s_flute_g = srf(.wood, .fluted_steel, 1.6, 0.92);
const s_dark_b = srf(.lacquer, .tech_panel, 1.5, 0.84);
const s_dark_r = srf(.lacquer, .tech_panel, 1.6, 0.80);
const s_tech_g = srf(.lacquer, .tech_panel, 1.6, 0.86);
const s_lumen = srf(.lumen, null, 1.0, 1.0);
const s_crim = srf(.ms_crimson, null, 1.0, 1.0);
const s_lamp = srf(.lamp, null, 1.0, 1.0);

pub fn buildAll(gpa: std.mem.Allocator, grid: *chunker.ChunkGrid, cfg: params.MapArch) !void {
    var tmp = CadMesh.init(gpa);
    defer tmp.deinit();
    try buildTerraces(&tmp, 0, cfg);
    try buildTerraces(&tmp, 1, cfg);
    try buildBlueCloister(&tmp, cfg);
    try buildRedCitadel(&tmp, cfg);
    try grid.scatterMesh(&tmp);
}

fn addSimArcRing(m: *CadMesh, c: Vec2, r_in: f32, r_out: f32, a_lo: f32, a_hi: f32, y_bot: f32, y_top: f32, segs: usize, side: Surf, top: Surf) !void {
    if (a_hi <= a_lo + 1e-4 or r_out <= r_in + 1e-4 or y_top <= y_bot + 1e-4) return;
    try ops.addArcRing(m, chunker.simToXZ(c), r_in, r_out, -a_hi, -a_lo, y_bot, y_top, segs, side, top);
}

fn ptClear(pt: Vec2, team: u8) bool {
    return T.wall(pt) >= 0.85 and T.pave(pt) >= 0.42 and !nearBuilding(pt, team);
}

fn terraceClear(core_sim: Vec2, team: u8, r_in: f32, r_out: f32, ang: f32) bool {
    const ca = @cos(ang);
    const sa = @sin(ang);
    for ([3]f32{ r_in + 0.12, (r_in + r_out) * 0.5, r_out - 0.12 }) |rs| {
        if (!ptClear(Vec2.init(core_sim.x + ca * rs, core_sim.y + sa * rs), team)) return false;
    }
    return true;
}

fn addClippedArcTier(m: *CadMesh, core_sim: Vec2, team: u8, r_in: f32, r_out: f32, a_lo: f32, a_hi: f32, min_arc: f32, h_above: f32, side: Surf, top: Surf, seam_s: ?Surf, cove_s: ?Surf) !void {
    if (a_hi <= a_lo + min_arc) return;
    const r_mid = (r_in + r_out) * 0.5;
    const steps: usize = @max(4, @as(usize, @intFromFloat(@ceil((a_hi - a_lo) * r_mid / 0.72))));
    const da = (a_hi - a_lo) / @as(f32, @floatFromInt(steps));
    var run_s: ?usize = null;
    for (0..steps + 1) |si| {
        const ok = if (si < steps) terraceClear(core_sim, team, r_in, r_out, a_lo + (@as(f32, @floatFromInt(si)) + 0.5) * da) else false;
        if (ok and run_s == null) {
            run_s = si;
        } else if (!ok and run_s != null) {
            const s0 = run_s.?;
            run_s = null;
            const seg_lo = a_lo + @as(f32, @floatFromInt(s0)) * da;
            const seg_hi = a_lo + @as(f32, @floatFromInt(si)) * da;
            if (si <= s0 or seg_hi - seg_lo < min_arc) continue;
            const fy = T.floor(Vec2.init(core_sim.x + @cos((seg_lo + seg_hi) * 0.5) * r_mid, core_sim.y + @sin((seg_lo + seg_hi) * 0.5) * r_mid));
            const n_arc: usize = @max(3, si - s0);
            try addSimArcRing(m, core_sim, r_in, r_out, seg_lo, seg_hi, fy - 0.14, fy + h_above, n_arc, side, top);
            if (seam_s) |ss| try addSimArcRing(m, core_sim, r_out, r_out + 0.11, seg_lo, seg_hi, fy - 0.10, fy + 0.032, n_arc, ss, ss);
            if (cove_s) |cs| try addSimArcRing(m, core_sim, r_out + 0.004, r_out + 0.056, seg_lo + 0.01, seg_hi - 0.01, fy + @max(0.05, h_above * 0.42), fy + @max(0.095, h_above * 0.64), n_arc, cs, cs);
        }
    }
}

fn buildTerraces(m: *CadMesh, team: u8, cfg: params.MapArch) !void {
    const core_sim = map.forTeam(map.core, team).mul(um);
    const fnt_sim = map.forTeam(map.fountain, team).mul(um);
    const core_y = T.floor(core_sim);
    const light_s = if (team == 0) s_lumen else s_crim;
    var lane_angs: [3]f32 = undefined;
    for (map.barracks, 0..) |bp_u, bi| {
        const bp = map.forTeam(bp_u, team).mul(um);
        lane_angs[bi] = std.math.atan2(bp.y - core_sim.y, bp.x - core_sim.x);
    }
    const ang_mid = lane_angs[1];
    const rel_a = wrapPi(lane_angs[0] - ang_mid);
    const rel_b = wrapPi(lane_angs[2] - ang_mid);
    const r0 = cfg.terrace_r_inner;
    const rm = cfg.terrace_r_outer;
    const hs = @max(cfg.terrace_curb_h, 0.12) / 0.14;
    const wedges = [2][2]f32{ .{ ang_mid + 0.205, ang_mid + @max(rel_a, rel_b) - 0.205 }, .{ ang_mid + @min(rel_a, rel_b) + 0.205, ang_mid - 0.205 } };
    for ([_]struct { r0: f32, r1: f32, h: f32, bl: bool, cv: bool }{
        .{ .r0 = r0, .r1 = r0 + 2.05, .h = 0.32 * hs, .bl = true, .cv = true },
        .{ .r0 = r0 + 4.42, .r1 = r0 + 6.82, .h = 0.185 * hs, .bl = true, .cv = false },
        .{ .r0 = r0 + 6.94, .r1 = r0 + 9.14, .h = 0.155 * hs, .bl = false, .cv = false },
        .{ .r0 = r0 + 11.42, .r1 = r0 + 13.72, .h = 0.078 * hs, .bl = false, .cv = false },
        .{ .r0 = r0 + 13.84, .r1 = @min(rm, r0 + 16.14), .h = 0.052 * hs, .bl = false, .cv = false },
    }) |tr| for (wedges) |wg| try addClippedArcTier(m, core_sim, team, tr.r0, tr.r1, wg[0], wg[1], 0.13, tr.h, if (tr.bl) s_riser_clay else s_curb_clay, s_deck_top, s_joint, if (tr.cv) light_s else null);
    for ([2][4]f32{ .{ r0 + 2.08, r0 + 4.38, 0.295 * hs, 0.185 * hs }, .{ r0 + 9.18, r0 + 11.38, 0.142 * hs, 0.078 * hs } }) |fl| {
        const dr = (fl[1] - fl[0]) / 5.0;
        for (0..5) |st| {
            const sr0 = fl[0] + @as(f32, @floatFromInt(st)) * dr;
            const sh = fl[2] + (fl[3] - fl[2]) * (@as(f32, @floatFromInt(st)) / 4.0);
            for (wedges) |wg| try addClippedArcTier(m, core_sim, team, sr0, sr0 + dr + 0.015, wg[0], wg[1], 0.15, sh, s_curb_clay, s_stair_tread, null, null);
        }
    }
    const r_b0 = @min(rm, r0 + 16.14);
    const dr_c = (r_b0 - r0) / 32.0;
    for ([4]struct { a: f32, s: f32 }{ .{ .a = wedges[0][0], .s = -1 }, .{ .a = wedges[0][1], .s = 1 }, .{ .a = wedges[1][0], .s = -1 }, .{ .a = wedges[1][1], .s = 1 } }) |ray| {
        const fwd = Vec2.init(@cos(ray.a), @sin(ray.a));
        const lat = Vec2.init(-fwd.y, fwd.x).mul(ray.s * 0.24);
        var rs: ?usize = null;
        for (0..33) |si| {
            const ok = if (si < 32) ptClear(core_sim.add(fwd.mul(r0 + (@as(f32, @floatFromInt(si)) + 0.5) * dr_c)).add(lat), team) else false;
            if (ok and rs == null) {
                rs = si;
            } else if (!ok and rs != null) {
                const ra = r0 + @as(f32, @floatFromInt(rs.?)) * dr_c;
                const rb = r0 + @as(f32, @floatFromInt(si)) * dr_c;
                rs = null;
                if (rb - ra < 2.2) continue;
                const rmid = (ra + rb) * 0.5;
                const pm = core_sim.add(fwd.mul(rmid)).add(lat);
                const ch = (0.34 - 0.16 * std.math.clamp((rmid - r0) / (r_b0 - r0), 0.0, 1.0)) * hs;
                try ops.xformBoxes(m, pm, T.floor(pm), ray.a, &.{ ops.bx(0, ch * 0.5 - 0.08, 0, (rb - ra) * 0.5, ch * 0.5 + 0.08, 0.25, s_curb_clay, s_deck_top, 0.04), ops.bx(0, ch + 0.008, 0, (rb - ra) * 0.48, 0.012, 0.055, s_steel, null, 0) });
            }
        }
    }
    try ops.addArcRing(m, chunker.simToXZ(core_sim), 5.14, 5.72, 0, std.math.tau, core_y - 0.12, core_y + 0.08, 56, s_curb_clay, s_deck_top);
    var notches = [4]f32{ wrapPi(std.math.atan2(fnt_sim.y - core_sim.y, fnt_sim.x - core_sim.x)), wrapPi(lane_angs[0]), wrapPi(lane_angs[1]), wrapPi(lane_angs[2]) };
    std.mem.sort(f32, &notches, {}, std.sort.asc(f32));
    for (0..4) |ni| {
        const aa = notches[ni] + 0.17;
        const ab = if (ni < 3) notches[ni + 1] - 0.17 else notches[0] + std.math.tau - 0.17;
        if (ab > aa + 0.08) {
            try addSimArcRing(m, core_sim, 5.20, 5.72, aa, ab, core_y + 0.07, core_y + 0.21, @max(6, @as(usize, @intFromFloat(@ceil((ab - aa) * 10.0)))), s_riser_clay, s_deck_top);
            for ([_]f32{ aa, ab }) |ca| try ops.xformBoxes(m, .{ .x = core_sim.x + @cos(ca) * 5.46, .y = core_sim.y + @sin(ca) * 5.46 }, core_y, ca, &.{ops.bx(0, 0.14, 0, 0.28, 0.08, 0.055, s_steel, s_steel, 0.015)});
        }
        try addSimArcRing(m, core_sim, 5.14, 6.02, notches[ni] - 0.15, notches[ni] + 0.15, core_y - 0.08, core_y + 0.055, 4, s_curb_clay, s_stair_tread);
    }
    const fnt_dir = fnt_sim.sub(core_sim).norm();
    const r_thr_b = core_sim.dist(fnt_sim) - 6.66;
    if (r_thr_b > 6.44) {
        const srun = (r_thr_b - 5.84) / 3.0;
        const hrun = (r_thr_b - 5.84) * 0.5;
        const tmid = core_sim.add(fnt_dir.mul((5.84 + r_thr_b) * 0.5));
        const vs = m.verts.items.len;
        for (0..3) |sti| {
            const sf: f32 = @floatFromInt(sti);
            const sh = (0.068 + sf * 0.044) * hs;
            try m.addBoxBeveled(v3(-hrun + (sf + 0.5) * srun, sh * 0.5 - 0.06, 0), v3(srun * 0.52, sh * 0.5 + 0.06, 2.15), 0.025, s_curb_clay, s_stair_tread);
        }
        for ([_]f32{ -2.35, 2.35 }) |cz| try ops.addBoxes(m, &.{ ops.bx(0, 0.10, cz, hrun + 0.04, 0.16, 0.17, s_curb_clay, s_deck_top, 0.03), ops.bx(0, 0.265, cz, hrun - 0.02, 0.012, 0.055, s_steel, null, 0) });
        ops.xformSim(m, vs, tmid, T.floor(tmid), std.math.atan2(fnt_dir.y, fnt_dir.x));
    }
}

fn buildBlueCloister(m: *CadMesh, cfg: params.MapArch) !void {
    const fnt = map.fountain.mul(um);
    const fxz = chunker.simToXZ(fnt);
    const by = T.floor(fnt);
    const y0 = by - 0.55;
    const r = cfg.blue_cloister_r;
    const h = cfg.blue_cloister_h;
    const ba = std.math.pi * 0.75;
    try ops.addArcs(m, fxz, &.{
        ops.ar(r - 0.80, r + 0.35, ba - 1.96, ba + 1.96, y0, by + h * 0.40, 34, s_conc_b, s_conc_sm),
        ops.ar(r - 0.25, r + 1.35, ba - 1.96, ba + 1.96, y0, by + 2.65, 34, s_conc_b, s_conc_sm),
        ops.ar(r + 0.62, r + 2.08, ba - 1.66, ba + 1.66, y0, by + h, 28, s_conc_b, s_conc_sm),
        ops.ar(r + 0.44, r + 2.24, ba - 1.68, ba + 1.68, by + h - 0.26, by + h + 0.08, 28, s_conc_curb45, s_conc_sm),
        ops.ar(r - 0.34, r - 0.18, ba - 1.72, ba + 1.72, by + h * 0.56, by + h * 0.72, 28, s_flute_b, s_steel_b),
        ops.ar(r + 0.50, r + 0.66, ba - 1.64, ba + 1.64, by + h * 0.76, by + h * 0.90, 26, s_flute_b, s_dark_b),
        ops.ar(r - 0.84, r - 0.76, ba - 1.72, ba + 1.72, by + 0.14, by + 0.22, 28, s_lumen, null),
        ops.ar(r - 0.30, r - 0.22, ba - 1.70, ba + 1.70, by + h * 0.43, by + h * 0.49, 28, s_lumen, null),
    });
    for (0..7) |ai| {
        const ang = (ba - 1.52) + 3.04 * (@as(f32, @floatFromInt(ai)) / 6.0);
        const va = m.verts.items.len;
        try ops.addBoxes(m, &.{ ops.bx(-0.02, by + h * 0.58, 0, 0.08, h * 0.18, 0.56, s_dark_b, null, 0), ops.bx(-0.14, by + h * 0.58, -0.66, 0.18, h * 0.20, 0.15, s_conc_b, s_conc_curb45, 0.03), ops.bx(-0.14, by + h * 0.58, 0.66, 0.18, h * 0.20, 0.15, s_conc_b, s_conc_curb45, 0.03), ops.bx(-0.16, by + h * 0.77, 0, 0.22, 0.07, 0.84, s_conc_curb45, s_steel_b, 0.025), ops.bx(-0.12, by + h * 0.71, 0, 0.04, 0.025, 0.48, s_lumen, null, 0) });
        m.transformRange(va, v3(fxz.x + @cos(ang) * (r - 0.24), 0, fxz.y + @sin(ang) * (r - 0.24)), -ang);
    }
    for (0..9) |pi| {
        const t = @as(f32, @floatFromInt(pi)) / 8.0;
        const ang = (ba - 1.62) + 3.24 * t;
        const ph = h * (0.94 + 0.22 * (1.0 - @abs(t - 0.5) * 2.0));
        const vs = m.verts.items.len;
        try ops.addBoxes(m, &.{ ops.bx(0.05, by + ph * 0.5 - 0.22, 0, 0.78, ph * 0.5 + 0.22, 0.52, s_conc_b, s_conc_sm, 0.06), ops.bx(0.78, by + ph * 0.24 - 0.15, 0, 0.32, ph * 0.24 + 0.15, 0.40, s_conc_b, s_conc_sm, 0.04), ops.bx(-0.78, by + ph * 0.48, 0, 0.16, ph * 0.45, 0.38, s_flute_b, s_steel_b, 0.03), ops.bx(0.02, by + ph + 0.05, 0, 0.84, 0.06, 0.56, s_steel_b, null, 0.02) });
        if (pi >= 3 and pi <= 5) try m.addBox(v3(-0.92, by + ph * 0.50, 0), v3(0.04, ph * 0.34, 0.06), s_lumen, s_lumen);
        m.transformRange(vs, v3(fxz.x + @cos(ang) * (r + 1.72), 0, fxz.y + @sin(ang) * (r + 1.72)), -ang);
    }
    for ([2]bool{ false, true }) |swap| {
        const anchor = if (swap) Vec2{ .x = 3.475, .y = 15.50 } else Vec2{ .x = 15.50, .y = 3.475 };
        const fy = T.floor(anchor);
        for ([3][7]f32{ .{ anchor.x, anchor.y, 0, 2.70, 1.65, 1.175, 0.05 }, .{ if (swap) 2.72 else 12.55, if (swap) 12.55 else 2.72, 0, 0.95, 1.65, 0.52, 0.04 }, .{ if (swap) 2.18 else 14.80, if (swap) 14.80 else 2.18, 0.05, 0.55, 1.70, 0.42, 0.04 } }) |wg| {
            try m.addBoxBeveled(sim3(.{ .x = wg[0], .y = wg[1] }, fy + 1.00 + wg[2]), if (swap) v3(wg[5], wg[4], wg[3]) else v3(wg[3], wg[4], wg[5]), wg[6], s_conc_b, s_conc_sm);
        }
    }
    try ops.addArcRing(m, fxz, 6.00, 6.54, 0, std.math.tau, by - 0.12, by + 0.12, 56, s_conc_curb45, s_conc_sm);
}

fn buildRedCitadel(m: *CadMesh, cfg: params.MapArch) !void {
    const fnt = map.turned(map.fountain).mul(um);
    const fxz = chunker.simToXZ(fnt);
    const by = T.floor(fnt);
    const y0 = by - 0.65;
    const r = cfg.red_citadel_r;
    const max_h = @max(cfg.red_citadel_h, 8.6);
    const blades: usize = @max(cfg.red_citadel_blades, 9);
    const a0 = -std.math.pi * 0.25 - 1.62;
    const a1 = -std.math.pi * 0.25 + 1.62;
    try ops.addArcs(m, fxz, &.{
        ops.ar(r - 1.15, r + 2.25, a0, a1, y0, by + 1.18, 30, s_conc_r, s_conc_65),
        ops.ar(r - 0.68, r + 1.85, a0 + 0.06, a1 - 0.06, by + 1.10, by + 2.08, 28, s_flute_r, s_dark_r),
        ops.ar(6.62, 6.84, a0 + 0.06, a1 - 0.06, by + 0.04, by + 0.22, 28, s_crim, null),
        ops.ar(7.10, 7.26, a0 + 0.12, a1 - 0.12, by + 0.12, by + 0.30, 26, s_crim, null),
        ops.ar(6.84, 7.10, a0 + 0.08, a1 - 0.08, by - 0.04, by + 0.10, 26, s_dark_r, null),
    });
    for (0..7) |ri| {
        const ra = (a0 + 0.22) + (a1 - a0 - 0.44) * (@as(f32, @floatFromInt(ri)) / 6.0);
        const pin = v3(fxz.x + @cos(ra) * 6.64, by + 0.08, fxz.y + @sin(ra) * 6.64);
        const pout = v3(fxz.x + @cos(ra) * 7.62, by + 0.14, fxz.y + @sin(ra) * 7.62);
        try bm(m, pin, pout, 0.26, 0.09, s_dark_r);
        try bm(m, pin.add(v3(0, 0.055, 0)), pout.add(v3(0, 0.055, 0)), 0.13, 0.045, s_crim);
    }
    for (0..blades) |bi| {
        const t = @as(f32, @floatFromInt(bi)) / @as(f32, @floatFromInt(blades - 1));
        const cw = 1.0 - @abs(t - 0.5) * 2.0;
        const ang = (a0 + 0.12) + (a1 - a0 - 0.24) * t;
        const bh = 4.8 + (max_h + 0.45 - 4.8) * std.math.pow(f32, cw, 0.76);
        const bw = (1.08 + 0.44 * cw) * 1.28;
        const bd = (1.48 + 0.72 * cw) * 1.18;
        const sy = by + bh * 0.87;
        const vs = m.verts.items.len;
        try ops.addBoxes(m, &.{ ops.bx(0.48, by + 1.05, 0, bd * 0.60, 1.45, bw * 0.58, s_conc_r, s_conc_65, 0.08), ops.bx(0.30, by + bh * 0.5 - 0.2, 0, bd * 0.52, bh * 0.5 + 0.2, bw * 0.52, s_conc_r, s_conc_65, 0.08), ops.bx(-bd * 0.18, by + bh * 0.50, -bw * 0.44, bd * 0.30, bh * 0.50, bw * 0.11, s_conc_r, s_conc_65, 0.04), ops.bx(-bd * 0.18, by + bh * 0.50, bw * 0.44, bd * 0.30, bh * 0.50, bw * 0.11, s_conc_r, s_conc_65, 0.04), ops.bx(0.04, by + bh + 0.14, 0, bd * 0.54, 0.22, bw * 0.56, s_conc_65, null, 0.05) });
        if (cw > 0.38) try m.addBoxBeveled(v3(0.14, by + bh + 0.58 * cw, 0), v3(bd * 0.38, 0.44 * cw, bw * 0.42), 0.05, s_conc_r, s_conc_65);
        try ops.addBoxes(m, &.{ ops.bx(-bd * 0.30, by + bh * 0.48, 0, 0.42, bh * 0.46, bw * 0.36, s_flute_r, s_dark_r, 0.04), ops.bx(-bd * 0.48, sy + 0.18, 0, 0.60, 0.18, bw * 0.48, s_dark_r, s_conc_65, 0.04), ops.bx(-bd * 0.50, sy - 0.02, 0, 0.48, 0.055, bw * 0.38, s_crim, null, 0), ops.bx(-bd * 0.54, by + bh * 0.46, -bw * 0.24, 0.075, bh * 0.42, 0.095, s_crim, null, 0), ops.bx(-bd * 0.54, by + bh * 0.46, bw * 0.24, 0.075, bh * 0.42, 0.095, s_crim, null, 0) });
        if (cw > 0.50) try ops.addBoxes(m, &.{ ops.bx(-bd * 0.58, by + bh * 0.48, 0, 0.085, bh * 0.45, 0.155, s_crim, null, 0), ops.bx(-bd * 0.36, by + bh + 0.26, 0, 0.24, 0.06, 0.14, s_crim, null, 0) });
        try m.addBoxBeveled(v3(bd * 0.72, by + bh * 0.32, 0), v3(0.54, bh * 0.34, bw * 0.28), 0.05, s_conc_r, s_conc_65);
        try bm(m, v3(bd * 1.02, by + 0.35, 0), v3(bd * 0.48, by + bh * 0.68, 0), 0.24, 0.28, s_steel);
        m.transformRange(vs, v3(fxz.x + @cos(ang) * (r + 0.35 + 0.60 * cw), 0, fxz.y + @sin(ang) * (r + 0.35 + 0.60 * cw)), -ang);
    }
    for ([2][4]f32{ .{ 135.2, 146.6, 127.6, 145.6 }, .{ 146.6, 135.2, 145.6, 127.6 } }) |w| try addSteppedWingWall(m, .{ .x = w[0], .y = w[1] }, .{ .x = w[2], .y = w[3] }, 2.20, 3.85, cfg.outer_wall_h + 0.15);
    for ([_]f32{ a0 - 0.14, a1 + 0.14 }) |pa| {
        const pxz = Vec2{ .x = fxz.x + @cos(pa) * (r + 0.65), .y = fxz.y + @sin(pa) * (r + 0.65) };
        const vp = m.verts.items.len;
        try ops.addBoxes(m, &.{ ops.bx(0, 0.35, 0, 1.18, 0.68, 1.24, s_dark_r, null, 0.06), ops.bx(0.08, 1.55, 0, 0.88, 0.92, 0.96, s_conc_r, s_conc_65, 0.06), ops.bx(0.04, 2.58, 0, 0.68, 0.24, 0.76, s_flute_r, s_steel, 0.04), ops.bx(-0.82, 1.58, 0, 0.05, 0.72, 0.09, s_crim, null, 0) });
        m.transformRange(vp, v3(pxz.x, T.floor(.{ .x = pxz.x, .y = -pxz.y }), pxz.y), -pa);
    }
    for ([3][4]f32{ .{ 120.5, 145.2, 2.85, 2.85 }, .{ 129.6, 145.4, 2.75, 2.75 }, .{ 145.2, 124.5, 2.85, 2.80 } }) |cp| try buildBunkerCupola(m, .{ .x = cp[0], .y = cp[1] }, cp[2], cp[3]);
    try ops.addArcRing(m, fxz, 6.00, 6.54, 0, std.math.tau, by - 0.12, by + 0.12, 56, s_conc_65, s_conc_65);
}

fn buildBunkerCupola(m: *CadMesh, sim_p: Vec2, r: f32, h: f32) !void {
    const by = T.floor(sim_p);
    const xz = chunker.simToXZ(sim_p);
    try ops.addCyls(m, xz, &.{ ops.cy(0, 0, by - 1.15, by + 0.44, r * 1.32, r * 1.22, 8, 0.16, s_conc_r, s_conc_65), ops.cy(0, 0, by + 0.36, by + h * 0.38, r * 1.12, r * 1.04, 8, 0.14, s_conc_r, s_conc_65), ops.cy(0, 0, by + h * 0.34, by + h * 0.54, r * 0.90, r * 0.88, 16, 0.06, s_dark_r, null) });
    try ops.addArcRing(m, xz, r * 0.88, r * 0.93, 0, std.math.tau, by + h * 0.41, by + h * 0.48, 16, s_crim, s_crim);
    try ops.addCyls(m, xz, &.{ ops.cy(0, 0, by + h * 0.52, by + h * 0.78, r * 0.96, r * 0.80, 16, 0.16, s_conc_r, s_conc_65), ops.cy(0, 0, by + h * 0.76, by + h * 0.96, r * 0.78, r * 0.58, 16, 0.15, s_conc_r, s_conc_65), ops.cy(0, 0, by + h * 0.94, by + h + 0.18, r * 0.46, r * 0.36, 12, 0.06, s_conc_65, s_steel) });
    for (0..8) |ri| {
        const ra = @as(f32, @floatFromInt(ri)) * std.math.tau / 8.0;
        const p_mid = v3(xz.x + @cos(ra) * (r * 0.76), by + h * 0.84, xz.y + @sin(ra) * (r * 0.76));
        try bm(m, v3(xz.x + @cos(ra) * (r * 0.94), by + h * 0.56, xz.y + @sin(ra) * (r * 0.94)), p_mid, 0.15, 0.14, s_steel);
        try bm(m, p_mid, v3(xz.x + @cos(ra) * (r * 0.40), by + h + 0.08, xz.y + @sin(ra) * (r * 0.40)), 0.13, 0.12, s_steel);
    }
    for (0..4) |ki| {
        const ang = @as(f32, @floatFromInt(ki)) * std.math.pi * 0.5 + 0.39;
        const vs = m.verts.items.len;
        try m.addBoxBeveled(v3(r * 0.98, by + h * 0.30, 0), v3(0.38, h * 0.36, 0.24), 0.04, s_conc_r, s_conc_65);
        m.transformRange(vs, v3(xz.x, 0, xz.y), -ang);
        const vv = m.verts.items.len;
        try ops.addBoxes(m, &.{ ops.bx(r * 0.98, by + h * 0.34, 0, 0.24, 0.32, 0.52, s_conc_r, s_conc_65, 0.03), ops.bx(r * 1.12, by + h * 0.32, 0, 0.12, 0.24, 0.40, s_dark_r, null, 0) });
        for ([_]f32{ -0.14, 0.0, 0.14 }) |ly| try m.addBox(v3(r * 1.18, by + h * 0.32 + ly, 0), v3(0.05, 0.032, 0.38), s_steel, s_steel);
        m.transformRange(vv, v3(xz.x, 0, xz.y), -(ang + std.math.pi * 0.25));
    }
}

fn addSteppedWingWall(m: *CadMesh, p0: Vec2, p1: Vec2, thick: f32, h0: f32, h1: f32) !void {
    const d = p1.sub(p0);
    const len = d.len();
    if (len < 0.2) return;
    const yaw = std.math.atan2(d.y, d.x);
    for (0..3) |si| {
        const tm = (@as(f32, @floatFromInt(si)) + 0.5) / 3.0;
        const pm = p0.add(d.mul(tm));
        const sh = h0 + (h1 - h0) * tm;
        const sl = len / 3.0 + 0.14;
        try ops.xformBoxes(m, pm, T.floor(pm), yaw, &.{ ops.bx(0, sh * 0.5 - 0.25, 0, sl * 0.5, sh * 0.5 + 0.25, thick * 0.5, s_conc_r, s_conc_65, 0.06), ops.bx(0, sh * 0.72, 0, sl * 0.42, 0.22, thick * 0.52, s_flute_r, null, 0.03) });
    }
}

fn extrudeInsetLayer(gpa: std.mem.Allocator, m: *CadMesh, src: []const Vec2, inset: f32, min_area: f32, y0: f32, y1: f32, side: Surf, top: Surf) !?[]Vec2 {
    const poly = try contour.offsetLoopClean(gpa, src, inset);
    if (poly.len < 3 or contour.loopStats(poly).area <= min_area) {
        gpa.free(poly);
        return null;
    }
    try ops.simExtrude(gpa, m, poly, y0, y1, side, top);
    return poly;
}

pub fn buildBaseGateWall(gpa: std.mem.Allocator, m: *CadMesh, loop: contour.Loop, cfg: params.MapArch) !void {
    const n = loop.pts.len;
    if (n < 3) return;
    const by = T.floor(loop.centroid);
    const h = cfg.base_wall_h;
    const cove_s = if ((loop.centroid.x + loop.centroid.y) > T.size) s_crim else s_lamp;
    const vs0 = m.verts.items.len;
    try ops.simExtrude(gpa, m, loop.pts, by - 0.55, by + h * 0.66, s_conc_g, s_conc_65);
    m.applyGroundAO(vs0, by, 0.42, 0.80);
    if (try extrudeInsetLayer(gpa, m, loop.pts, 0.26, 1.0, by + h * 0.63, by + h * 0.79, s_flute_g, s_conc_65)) |in1| {
        defer gpa.free(in1);
        if (try extrudeInsetLayer(gpa, m, loop.pts, 0.05, 1.2, by + h * 0.78, by + h, s_conc_curb45, s_conc_65)) |cap| {
            defer gpa.free(cap);
            if (try extrudeInsetLayer(gpa, m, loop.pts, 0.36, 0.9, by + h - 0.02, by + h + 0.14, s_conc_curb45, s_conc_65)) |crown| {
                defer gpa.free(crown);
                const ry = by + h + 0.14;
                if (T.wall(loop.centroid) < -0.55) try addGateRoofHousing(m, loop.centroid, ry, 0.78, cove_s);
                var racc: f32 = 3.8;
                for (0..crown.len) |ci| {
                    const ca = crown[ci];
                    const cb = crown[(ci + 1) % crown.len];
                    const clen = ca.dist(cb);
                    if (clen < 0.2) continue;
                    const cin = contour.leftNormal(ca, cb);
                    var sp = 7.6 - racc;
                    while (sp <= clen) : (sp += 7.6) {
                        const hp = ca.lerp(cb, sp / clen).add(cin.mul(0.32));
                        if (T.wall(hp) < -0.58 and hp.dist(loop.centroid) > 2.4) try addGateRoofHousing(m, hp, ry, std.math.atan2(cb.y - ca.y, cb.x - ca.x), cove_s);
                    }
                    racc = @mod(racc + clen, 7.6);
                }
            }
        }
    }
    var dist_acc: f32 = 1.6;
    for (0..n) |i| {
        const prev = loop.pts[(i + n - 1) % n];
        const p0 = loop.pts[i];
        const p1 = loop.pts[(i + 1) % n];
        const slen = p0.dist(p1);
        if (slen < 0.05) continue;
        if (p0.sub(prev).norm().dot(p1.sub(p0).norm()) < 0.85) {
            const bis = contour.leftNormal(prev, p0).add(contour.leftNormal(p0, p1)).norm();
            const pp = p0.add(bis.mul(0.62));
            if (T.wall(pp) < -0.44) try ops.xformBoxes(m, pp, by, std.math.atan2(bis.y, bis.x), &.{ ops.bx(0, h * 0.55 - 0.14, 0, 0.40, h * 0.55 + 0.14, 0.40, s_conc_g, s_conc_65, 0.05), ops.bx(0, h + 0.18, 0, 0.44, 0.10, 0.44, s_conc_curb45, s_conc_65, 0.03), ops.bx(-0.41, h * 0.56, 0, 0.03, h * 0.34, 0.07, cove_s, null, 0) });
        }
        try bm(m, sim3(p0, by + h * 0.77), sim3(p1, by + h * 0.77), 0.065, 0.045, cove_s);
        const nin = contour.leftNormal(p0, p1);
        const eyaw = std.math.atan2(p1.y - p0.y, p1.x - p0.x);
        var spos = 3.2 - dist_acc;
        while (spos <= slen) : (spos += 3.2) try ops.xformBoxes(m, p0.lerp(p1, spos / slen).sub(nin.mul(0.04)), by, eyaw, &.{ ops.bx(0, h * 0.48 - 0.12, 0, 0.22, h * 0.48 + 0.12, 0.24, s_conc_g, s_conc_65, 0.035), ops.bx(0, h * 0.88, 0, 0.24, 0.08, 0.27, s_conc_curb45, s_conc_65, 0.02) });
        dist_acc = @mod(dist_acc + slen, 3.2);
    }
}

fn addGateRoofHousing(m: *CadMesh, sim_p: Vec2, roof_y: f32, yaw: f32, cove_s: Surf) !void {
    const vs = m.verts.items.len;
    try ops.addBoxes(m, &.{ ops.bx(0, 0.16, 0, 0.42, 0.17, 0.28, s_tech_g, s_steel_g, 0.03), ops.bx(-0.22, 0.34, 0, 0.045, 0.025, 0.22, s_steel_g, null, 0), ops.bx(0, 0.34, 0, 0.045, 0.025, 0.22, s_steel_g, null, 0), ops.bx(0.22, 0.34, 0, 0.045, 0.025, 0.22, s_steel_g, null, 0), ops.bx(0.26, 0.80, 0.16, 0.055, 0.055, 0.055, cove_s, null, 0) });
    try ops.addBeam(m, v3(0.26, 0.32, 0.16), v3(0.26, 0.78, 0.16), 0.04, 0.04, v3(1, 0, 0), s_steel_g);
    ops.xformSim(m, vs, sim_p, roof_y, yaw);
}

fn nearBuilding(p: Vec2, team: u8) bool {
    if (p.dist(map.forTeam(map.core, team).mul(um)) < 6.15 or p.dist(map.forTeam(map.fountain, team).mul(um)) < 6.75 or p.dist(map.forTeam(map.fountain.add(.{ .x = 60, .y = 740 }), team).mul(um)) < 2.45) return true;
    for (map.towers) |t| if (p.dist(map.forTeam(t.p, team).mul(um)) < 2.45) return true;
    for (map.barracks) |b| if (p.dist(map.forTeam(b, team).mul(um)) < 3.05) return true;
    return false;
}

fn wrapPi(a: f32) f32 {
    var x = a;
    while (x > std.math.pi) x -= std.math.tau;
    while (x < -std.math.pi) x += std.math.tau;
    return x;
}
