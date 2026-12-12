const std = @import("std");
const math = @import("math");
const T = @import("../sim/terrain.zig");
const params = @import("params.zig");
const mesh_mod = @import("mesh.zig");
const ops = @import("ops.zig");
const contour = @import("contour.zig");
const chunker = @import("chunker.zig");
const aerospace = @import("aerospace.zig");

const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;
const v3 = ops.v3;
const sim3 = ops.simP3;
const bm = ops.bm;
const ibm = ops.ibm;
const sf = mesh_mod.sf;
const sfE = ops.sfE;
const lerp3 = ops.lerp3;
const s2w = ops.s2w;
const triRod = ops.triRod;
const y_up = ops.y_up;

fn hash1(x: f32, y: f32, seed: u32) f32 {
    return std.math.clamp(ops.hash1(x, y, seed), 0.0, 0.999999);
}

const dragon_pit = Vec2{ .x = 98.0, .y = 48.0 };
const baron_pit = Vec2{ .x = 48.0, .y = 98.0 };
const dragon_crane = Vec2{ .x = 104.8, .y = 41.8 };
const baron_crane = Vec2{ .x = 41.2, .y = 104.2 };

const s_plinth_side = sf(.clay, .concrete_curb, 2.0, 0.94);
const s_plinth_top = sf(.clay, .concrete_panel, 2.4, 0.95);
const s_plinth_bev = sfE(.clay, .concrete_curb, 2.0, 0.96, 0.78);
const s_wall_outer = sf(.clay, .ruin_concrete, 2.2, 0.94);
const s_wall_dark = sf(.stone, .ruin_concrete, 2.1, 0.90);
const s_wall_cap = sfE(.clay, .concrete_curb, 1.9, 0.97, 0.68);
const s_slab_top = sfE(.clay, .concrete_panel, 2.2, 0.96, 0.64);
const s_slab_edge = sfE(.stone, .ruin_concrete, 1.6, 0.88, 0.44);
const s_deck_top = sf(.clay, .concrete_panel, 2.3, 0.95);
const s_rubble = sfE(.stone, .ruin_concrete, 1.4, 0.88, 0.66);
const s_rubble_lt = sfE(.clay, .concrete_panel, 1.6, 0.94, 0.72);
const s_flute: Surf = .{ .mat = .bough, .band = .fluted_steel, .u_scale = 1.4, .ao = 0.88, .metal_override = 0.48 };
const s_steel = sf(.hemp, .structural_steel, 1.2, 0.90);
const s_steel_dk = sf(.soot, .structural_steel, 1.2, 0.86);
const s_pipe = sf(.hemp, .industrial_pipe, 1.5, 0.90);
const s_pipe_dk: Surf = .{ .mat = .bough, .band = .industrial_pipe, .u_scale = 1.4, .ao = 0.86, .metal_override = 0.56 };
const s_tech = sf(.lacquer, .tech_panel, 1.5, 0.84);
const s_tech_mid = sf(.soot, .tech_panel, 1.5, 0.86);
const s_rebar = sfE(.soot, .structural_steel, 0.8, 0.84, 0.62);
const s_rebar_lt = sfE(.hemp, .structural_steel, 0.8, 0.82, 0.64);
const s_cable: Surf = .{ .mat = .soot, .band = null, .ao = 0.82, .rough_override = 0.42, .metal_override = 0.28 };

const ShearFace = struct { vert_idx: usize, sim_mid: Vec2, y_lo: f32, y_hi: f32, out_dir: Vec3, side_dir: Vec3, width: f32, forward_drop: bool };
const BreachSpan = struct { start_seg: usize, end_seg: usize, len_segs: usize, face_a: ?ShearFace = null, face_b: ?ShearFace = null };
const AeroMount = struct { pos: Vec2, sym: Vec2, r_thick: f32, clear_r: f32, is_red: bool, kind: enum { lander_rocket, launch_rocket, satellite, rooftop_solar } };
const arch_cfgs = [4]struct { shell_add: f32, shell_cap: f32, h_lo_k: f32, h_hi_k: f32, n_hi_thresh: usize, n_lo: usize, n_hi: usize, frac_base: f32, frac_rand: f32, asym_slots: bool, max_crest: usize, cable_n: usize, cable_off: f32 }{
    .{ .shell_add = 0.00, .shell_cap = 0.78, .h_lo_k = 0.94, .h_hi_k = 1.10, .n_hi_thresh = 9, .n_lo = 1, .n_hi = 2, .frac_base = 0.44, .frac_rand = 0.11, .asym_slots = true, .max_crest = 1, .cable_n = 4, .cable_off = 0.0 },
    .{ .shell_add = 0.06, .shell_cap = 0.76, .h_lo_k = 0.88, .h_hi_k = 1.00, .n_hi_thresh = 9, .n_lo = 1, .n_hi = 2, .frac_base = 0.37, .frac_rand = 0.10, .asym_slots = true, .max_crest = 1, .cable_n = 5, .cable_off = 1.7 },
    .{ .shell_add = 0.00, .shell_cap = 0.78, .h_lo_k = 0.92, .h_hi_k = 1.05, .n_hi_thresh = 11, .n_lo = 2, .n_hi = 3, .frac_base = 0.46, .frac_rand = 0.10, .asym_slots = false, .max_crest = 2, .cable_n = 6, .cable_off = 3.9 },
    .{ .shell_add = 0.10, .shell_cap = 0.82, .h_lo_k = 0.72, .h_hi_k = 1.18, .n_hi_thresh = 12, .n_lo = 2, .n_hi = 3, .frac_base = 0.28, .frac_rand = 0.10, .asym_slots = false, .max_crest = 1, .cable_n = 4, .cable_off = 6.3 },
};
const arch_builders = [4]*const fn (*RuinCtx) anyerror!void{ buildFactoryHall, buildConduitBunker, buildViaductRuin, buildPitFortification };
const RuinCtx = struct { m: *CadMesh, in1: []const Vec2, in_shell: []const Vec2, seg_lens: []const f32, y_a: []f32, y_b: []f32, is_breach: []bool, breaches: []BreachSpan, shears: []ShearFace, anchor: ?Vec2, avg_floor: f32, y_plinth: f32, y_deck: f32, arch_id: u8, pit_center: Vec2, pit_crane: Vec2, c_seed: f32, c_seed2: f32, mount: ?AeroMount, cfg: params.MapArch };

fn segMid(pts: []const Vec2, i: usize) Vec2 {
    return pts[i].lerp(pts[(i + 1) % pts.len], 0.5);
}
fn segOut(pts: []const Vec2, i: usize) Vec2 {
    return contour.leftNormal(pts[i], pts[(i + 1) % pts.len]).mul(-1.0);
}
fn segYt(c: *const RuinCtx, i: usize) f32 {
    return (c.y_a[i] + c.y_b[i]) * 0.5;
}
fn finishProp(m: *CadMesh, v0: usize, pos: Vec3, yaw: f32, ao_r: f32, ao_f: f32) void {
    m.transformRange(v0, pos, yaw);
    m.applyGroundAO(v0, pos.y, ao_r, ao_f);
}
fn ruinSide(base: Surf, h: f32) struct { surf: Surf, u_scale: f32 } {
    var s = base;
    if (h < 1.85) s.v_sub = .{ 1.0 - std.math.clamp(h / 2.40, 0.16, 1.0), 1.0 };
    return .{ .surf = s, .u_scale = @max(4.0 * (h / @max(s.v_sub[1] - s.v_sub[0], 0.05)), 4.0) };
}
fn emitCapOrTri(m: *CadMesh, p0: Vec2, p1: Vec2, q0: Vec2, q1: Vec2, yp0: f32, yp1: f32, yq0: f32, yq1: f32, ua: f32, ub: f32, thresh: f32, s: Surf) !void {
    if (p1.sub(p0).dot(q1.sub(q0)) > thresh) {
        try m.addQuadUV(sim3(p0, yp0), sim3(p1, yp1), sim3(q1, yq1), sim3(q0, yq0), ua, ub, s);
    } else {
        const vb = s.vBounds();
        try m.addTri(sim3(p0, yp0), sim3(p1, yp1), sim3(q0.lerp(q1, 0.5), (yq0 + yq1) * 0.5), .{ ua, vb[1] }, .{ ub, vb[1] }, .{ (ua + ub) * 0.5, vb[0] }, s);
    }
}
fn hookRod(m: *CadMesh, p0: Vec3, p1: Vec3, cond: bool, p2: Vec3, r0: f32, r1: f32, s: Surf) !void {
    try triRod(m, p0, p1, r0, s);
    if (cond) try triRod(m, p1, p2, r1, s);
}

pub fn buildRuinIsland(gpa: std.mem.Allocator, m: *CadMesh, loop: contour.Loop, is_pit: bool, cfg: params.MapArch) !void {
    if (loop.pts.len < 3) return;
    const cs1 = hash1(loop.centroid.x * 0.17, loop.centroid.y * 0.23, cfg.seed);
    const cs2 = hash1(loop.centroid.x * 0.41 + 3.1, loop.centroid.y * 0.29 - 1.7, cfg.seed +% 19);
    const aid: u8 = if (is_pit) 3 else @intCast(hashU32(loop.centroid, cfg.seed) % 3);
    var min_f: f32 = 1e9;
    var avg_f: f32 = 0;
    for (loop.pts) |p| {
        const fy = T.floor(p);
        min_f = @min(min_f, fy);
        avg_f += fy;
    }
    avg_f /= @as(f32, @floatFromInt(loop.pts.len));
    const y_pl = avg_f + @max(cfg.ruin_plinth_h * 0.78, 0.34);
    try buildGroundedPlinth(gpa, m, loop.pts, min_f - 0.72, avg_f, y_pl);
    const mount = classifyAeroMount(loop, is_pit, cfg);
    const in1 = try contour.offsetLoopClean(gpa, loop.pts, 0.28);
    defer gpa.free(in1);
    const shell_t = @min(std.math.clamp(cfg.ruin_core_inset - 0.28, 0.44, 0.78) + arch_cfgs[aid].shell_add, arch_cfgs[aid].shell_cap);
    var compact_pts: []const Vec2 = loop.pts;
    if (in1.len >= 3 and contour.loopStats(in1).area >= 1.55) {
        const in_sh = try contour.offsetLoop(gpa, in1, shell_t);
        defer gpa.free(in_sh);
        const in_dk = try contour.offsetLoopClean(gpa, in1, shell_t - 0.05);
        defer gpa.free(in_dk);
        if (in1.len >= 6 and in_dk.len >= 3 and contour.loopStats(in_sh).area > 2.6 and contour.loopStats(in_dk).area > 2.1 and for (in_sh) |p| {
            if (T.wall(p) > -0.38) break false;
        } else true) return buildHollowRuin(gpa, m, loop, in1, in_sh, in_dk, avg_f, y_pl, aid, cs1, cs2, mount, cfg);
        compact_pts = in1;
    }
    try buildCompactRuin(gpa, m, compact_pts, loop.centroid, avg_f, y_pl, cs1, cs2, cfg);
    if (mount) |mt| try addAeroMount(m, mt, y_pl, cfg);
}

pub fn addRebarCage(m: *CadMesh, origin: Vec3, out_dir: Vec3, side_dir: Vec3, width: f32, height: f32, seed: f32) !void {
    const fwd = if (out_dir.dot(out_dir) > 1e-8) out_dir.norm() else v3(1, 0, 0);
    var sr = side_dir.sub(fwd.mul(side_dir.dot(fwd)));
    if (sr.dot(sr) < 1e-6) sr = (if (@abs(fwd.y) < 0.9) y_up else v3(1, 0, 0)).cross(fwd).norm();
    const side = sr.norm();
    const w = std.math.clamp(width, 0.22, 3.2);
    const h = std.math.clamp(height, 0.24, 3.8);
    if (@abs(fwd.y) >= 0.70) {
        const dax = fwd.cross(side).norm();
        const nc: usize = @intFromFloat(std.math.clamp(@floor(w / 0.36), 3.0, 4.0));
        const np: usize = if (h >= 0.38) 2 else 1;
        var ties: [2][2]Vec3 = undefined;
        var has_t = [2]bool{ false, false };
        for (0..np) |ri| {
            var ends = [4]Vec3{ origin, origin, origin, origin };
            var any = false;
            for (0..nc) |ci| {
                const r0 = hash1(@as(f32, @floatFromInt(ci)) * 1.7 + seed * 11.3, @as(f32, @floatFromInt(ri)) * 3.1, 101);
                const r1 = hash1(@as(f32, @floatFromInt(ci)) * 2.9 + seed * 7.1, @as(f32, @floatFromInt(ri)) * 5.3, 211);
                if (nc >= 4 and r0 < 0.14) continue;
                const pb = origin.add(side.mul((if (nc == 1) 0.0 else (@as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(nc - 1)) - 0.5)) * (w * 0.86) + (r1 - 0.5) * 0.05)).add(dax.mul(if (np == 1) 0.0 else (@as(f32, @floatFromInt(ri)) - 0.5) * (h * 0.58))).sub(fwd.mul(0.08));
                const lm = 0.32 + 0.46 * r0;
                const pm = pb.add(fwd.mul(lm)).add(side.mul((r1 - 0.5) * 0.14).add(dax.mul((r0 - 0.5) * 0.10)));
                try hookRod(m, pb, pm, r1 > 0.52, pm.add(fwd.mul(0.14 + 0.14 * r1)).add(side.mul((r0 - 0.5) * 0.24)).add(dax.mul((r1 - 0.5) * 0.14)), 0.019, 0.015, if ((ci + ri) % 3 == 0) s_rebar_lt else s_rebar);
                const ea = pb.add(fwd.mul(0.16));
                const eb = pb.add(fwd.mul(@min(lm * 0.72, 0.36)));
                if (!any) {
                    ends[0] = ea;
                    ends[2] = eb;
                }
                ends[1] = ea;
                ends[3] = eb;
                any = true;
            }
            if (any and ends[0].dist(ends[1]) > 0.18) {
                try triRod(m, ends[0], ends[1], 0.014, s_rebar);
                try triRod(m, ends[2], ends[3], 0.013, s_rebar_lt);
                ties[ri] = .{ ends[2], ends[3] };
                has_t[ri] = true;
            }
        }
        if (has_t[0] and has_t[1]) for ([2]f32{ 0.32, 0.74 }, 0..) |tf, ti| try triRod(m, lerp3(ties[0][0], ties[0][1], tf), lerp3(ties[1][0], ties[1][1], tf), 0.013, if (ti == 0) s_rebar else s_rebar_lt);
        return;
    }
    var up = fwd.cross(side);
    up = if (up.dot(up) < 1e-6) y_up else up.norm();
    if (up.y < 0.0) up = up.mul(-1.0);
    const np: usize = if (w >= 0.34) 2 else 1;
    const nr: usize = if (h >= 1.35) 4 else 3;
    const rs_k = std.math.clamp(h * 0.58, 0.62, 1.20);
    const px = if (np == 2) [2]f32{ -w * 0.36, w * 0.36 } else [2]f32{ 0, 0 };
    var ry = [4]f32{ 0, 0, 0, 0 };
    for (0..nr) |ri| ry[ri] = h * (0.16 + 0.78 * (@as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(nr - 1))));
    var gmax: f32 = 0;
    for (0..np) |pi| {
        var pmax: f32 = 0;
        var rr = [4]f32{ 0, 0, 0, 0 };
        for (0..nr) |ri| {
            const ha = hash1(@as(f32, @floatFromInt(pi * 11 + ri * 17)) + seed * 19.7, seed * 3.3, 307);
            const hb = hash1(@as(f32, @floatFromInt(pi * 7 + ri * 13)) + seed * 7.9, seed * 8.1, 419);
            if (nr >= 4 and ri > 0 and ri + 1 < nr and ha < 0.12) continue;
            rr[ri] = (0.38 + 0.56 * ha) * rs_k * (0.68 + 0.44 * @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(nr - 1)));
            pmax = @max(pmax, rr[ri]);
            gmax = @max(gmax, rr[ri]);
            const sf_o = px[pi] + (hb - 0.5) * 0.03;
            const uf = ry[ri] + (ha - 0.5) * 0.04;
            const pm = origin.add(side.mul(sf_o + (hb - 0.5) * 0.06)).add(up.mul(uf - 0.03 * hb)).add(fwd.mul(rr[ri]));
            try hookRod(m, origin.add(side.mul(sf_o)).add(up.mul(uf)).sub(fwd.mul(0.08)), pm, hb > 0.54, pm.add(fwd.mul(0.18 + 0.22 * hb)).add(up.mul(-(0.06 + 0.18 * ha))).add(side.mul((hb - 0.72) * 0.26)), 0.020, 0.016, if ((pi + ri) % 3 == 0) s_rebar_lt else s_rebar);
        }
        for (0..if (pi == 0 and pmax > 0.74 * rs_k) @as(usize, 3) else 2) |si| {
            const do = @as([3]f32, .{ 0.18, 0.44, 0.70 })[si] * rs_k;
            if (pmax < do + 0.04) continue;
            const hv = hash1(seed * 5.7 + @as(f32, @floatFromInt(pi * 5 + si * 7)) * 3.1, width, 509);
            var yb: ?f32 = null;
            for (0..nr) |ri| if (rr[ri] >= do - 0.04) {
                yb = @min(yb orelse ry[ri], ry[ri]);
            };
            if (yb) |y_lo| try triRod(m, origin.add(fwd.mul(do)).add(side.mul(px[pi])).add(up.mul(y_lo - 0.05)), origin.add(fwd.mul(do + (hv - 0.5) * 0.07)).add(side.mul(px[pi] + (hv - 0.5) * 0.05)).add(up.mul(ry[nr - 1] + 0.14 + 0.26 * hv)), 0.015, if ((si + pi) % 2 == 0) s_rebar else s_rebar_lt);
        }
    }
    if (np == 2) for ([2]f32{ 0.22 * rs_k, 0.44 * rs_k }, [2]usize{ nr - 1, 1 }) |td, tr| if (gmax > td + 0.05) {
        const b = origin.add(fwd.mul(td)).add(up.mul(ry[tr]));
        try triRod(m, b.add(side.mul(px[0] - 0.03)), b.add(side.mul(px[1] + 0.03)), 0.015, s_rebar);
    };
}

pub fn addCableBundle(m: *CadMesh, p0: Vec3, p1: Vec3, count: usize, sag: f32, spread: f32, seed: f32) !void {
    const nc = std.math.clamp(count, 1, 6);
    const span = p0.dist(p1);
    if (span < 0.25) return;
    const dir = p1.sub(p0).mul(1.0 / span);
    var rt = dir.cross(y_up);
    rt = if (rt.dot(rt) < 1e-6) v3(1, 0, 0) else rt.norm();
    const steps: usize = if (span > 6.5) 6 else if (span > 2.6) 5 else 4;
    const cr = std.math.clamp(spread * 0.42, 0.07, 0.14);
    try triRod(m, p0.sub(dir.mul(0.08)), p0.add(dir.mul(0.12)), cr, s_steel_dk);
    try triRod(m, p1.sub(dir.mul(0.12)), p1.add(dir.mul(0.08)), cr, s_steel_dk);
    for (0..nc) |ci| {
        const ha = hash1(@as(f32, @floatFromInt(ci)) * 3.7 + seed * 13.1, span, 613);
        const hb = hash1(@as(f32, @floatFromInt(ci)) * 5.9 + seed * 17.3, sag, 719);
        const fi = if (nc == 1) 0.5 else @as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(nc - 1));
        const tc = fi - 0.5;
        try ops.addCableDrape(m, p0.add(rt.mul(tc * spread + (ha - 0.5) * spread * 0.36)).add(y_up.mul((0.5 - fi) * spread * 0.65 + (hb - 0.5) * spread * 0.28)), p1.add(rt.mul(-tc * spread * 0.42 + (hb - 0.5) * spread * 0.52)).add(y_up.mul((0.5 - fi) * spread * 0.55 + (ha - 0.5) * spread * 0.30)), sag * (0.68 + 0.64 * fi + 0.24 * ha), rt.mul((hb - 0.5) * spread * 0.95), (0.032 + 0.017 * hb) * 1.08, steps, 3, true, s_cable);
    }
}

fn buildGroundedPlinth(gpa: std.mem.Allocator, m: *CadMesh, pts: []const Vec2, y_bot: f32, avg_floor: f32, y_plinth: f32) !void {
    const vs = m.verts.items.len;
    const y_lip = y_plinth - 0.08;
    const in_bev = try contour.offsetLoop(gpa, pts, 0.08);
    defer gpa.free(in_bev);
    const in_bc = try contour.offsetLoopClean(gpa, pts, 0.08);
    defer gpa.free(in_bc);
    if (y_lip > y_bot + 0.12 and in_bc.len >= 3 and contour.loopStats(in_bc).area > 0.75) {
        const pl = ruinSide(s_plinth_side, @max(y_lip - y_bot, 0.35));
        var u_acc: f32 = 0;
        for (0..pts.len) |idx| {
            const nxt = (idx + 1) % pts.len;
            const sl = pts[idx].dist(pts[nxt]);
            if (sl < 1e-4) continue;
            const du = sl / pl.u_scale;
            try ops.addWallStrip(m, pts[idx], pts[nxt], y_bot, y_bot, y_lip, y_lip, u_acc, u_acc + du, pl.surf);
            try emitCapOrTri(m, pts[idx], pts[nxt], in_bev[idx], in_bev[nxt], y_lip, y_lip, y_plinth, y_plinth, u_acc, u_acc + du, 0.005, s_plinth_bev);
            u_acc += du;
        }
        try ops.simPolyCap(gpa, m, in_bc, y_plinth, s_plinth_top, false);
    } else try ops.simExtrude(gpa, m, pts, y_bot, y_plinth, s_plinth_side, s_plinth_top);
    m.applyGroundAO(vs, avg_floor, 0.42, 0.62);
}

fn buildHollowRuin(gpa: std.mem.Allocator, m: *CadMesh, loop: contour.Loop, in1: []const Vec2, in_shell: []const Vec2, in_deck: []const Vec2, avg_floor: f32, y_plinth: f32, arch_id: u8, c_seed: f32, c_seed2: f32, mount_opt: ?AeroMount, cfg: params.MapArch) !void {
    const n1 = in1.len;
    const ac = arch_cfgs[arch_id];
    const h_lo = (if (arch_id == 3) cfg.pit_ring_h else cfg.ruin_wall_h_min) * ac.h_lo_k;
    const h_hi = (if (arch_id == 3) cfg.pit_ring_h else cfg.ruin_wall_h_max) * ac.h_hi_k;
    const y_deck = avg_floor + @max(cfg.ruin_plinth_h * 0.86, 0.48);
    const flts = try gpa.alloc(f32, n1 * 3);
    defer gpa.free(flts);
    const seg_lens = flts[0..n1];
    const y_a = flts[n1 .. 2 * n1];
    const y_b = flts[2 * n1 .. 3 * n1];
    const is_br = try gpa.alloc(bool, n1);
    defer gpa.free(is_br);
    @memset(is_br, false);
    var total_p: f32 = 0;
    const ph_off: usize = @intFromFloat(@floor(c_seed * @as(f32, @floatFromInt(n1))));
    for (0..n1) |idx| {
        seg_lens[idx] = in1[idx].dist(in1[(idx + 1) % n1]);
        total_p += seg_lens[idx];
        const hv = @max(h_lo + (h_hi - h_lo) * std.math.clamp((0.48 + 0.40 * @sin(@as(f32, @floatFromInt(idx)) * std.math.tau / @as(f32, @floatFromInt(n1)) + c_seed * std.math.tau)) * 0.52 + hash1(@as(f32, @floatFromInt(((idx + ph_off) % n1) / 2)) * 3.17 + c_seed * 19.0, c_seed2 * 9.3, cfg.seed +% 31) * 0.58, 0.0, 1.0) + (hash1(@as(f32, @floatFromInt(idx)) * 2.41, c_seed * 13.7, cfg.seed +% 67) - 0.5) * 0.42, (y_deck - avg_floor) + 0.65);
        y_a[idx] = avg_floor + hv;
        y_b[idx] = avg_floor + hv;
    }
    const is_drg = loop.centroid.dist(dragon_pit) < loop.centroid.dist(baron_pit);
    var br_buf: [4]BreachSpan = undefined;
    var sh_buf: [20]ShearFace = undefined;
    var c: RuinCtx = .{ .m = m, .in1 = in1, .in_shell = in_shell, .seg_lens = seg_lens, .y_a = y_a, .y_b = y_b, .is_breach = is_br, .breaches = br_buf[0..0], .shears = sh_buf[0..0], .anchor = if (arch_id == 3) null else findInteriorAnchor(in_deck, loop.centroid), .avg_floor = avg_floor, .y_plinth = y_plinth, .y_deck = y_deck, .arch_id = arch_id, .pit_center = if (is_drg) dragon_pit else baron_pit, .pit_crane = if (is_drg) dragon_crane else baron_crane, .c_seed = c_seed, .c_seed2 = c_seed2, .mount = mount_opt, .cfg = cfg };
    c.breaches = br_buf[0..carveBreaches(&c, &br_buf, total_p, h_lo, ph_off)];
    c.shears = sh_buf[0..try emitHollowWalls(&c, &sh_buf)];
    try ops.simPolyCap(gpa, m, in_deck, y_deck, s_deck_top, false);
    try addVariableWallMassing(&c);
    if (cfg.ruin_rubble_density > 0.05) try addBreachAndShoulderRubble(&c);
    if (mount_opt) |mt| try addAeroMount(m, mt, y_deck, cfg);
    try arch_builders[arch_id](&c);
    if (arch_id != 2) try addBreachRebarAndCables(&c, ac.cable_n, c_seed + ac.cable_off);
    if (cfg.ruin_rebar_density > 0.20) {
        var cr: usize = 0;
        for (0..n1) |idx| {
            if (cr >= ac.max_crest) break;
            if (is_br[idx] or seg_lens[idx] < 1.15) continue;
            const hr = hash1(@as(f32, @floatFromInt(idx)) * 4.7, c_seed * 23.1, cfg.seed +% 131);
            const mid = segMid(in1, idx).lerp(segMid(in_shell, idx), 0.5);
            if (hr > cfg.ruin_rebar_density * 0.48 or (arch_id == 3 and mid.dist(c.pit_crane) < 3.5)) continue;
            try addRebarCage(m, sim3(mid, segYt(&c, idx)), y_up, s2w(in1[(idx + 1) % n1].sub(in1[idx])).norm(), @min(seg_lens[idx] * 0.62, 1.45), 0.44, hr + c_seed);
            cr += 1;
        }
    }
}

fn carveBreaches(c: *RuinCtx, buf: *[4]BreachSpan, total_p: f32, h_lo: f32, ph_off: usize) usize {
    const n1 = c.in1.len;
    const ac = arch_cfgs[c.arch_id];
    const scale = std.math.clamp(c.cfg.ruin_breach_chance, 0.0, 1.0);
    if (n1 < 6 or scale <= 0.08) return 0;
    const pref = Vec2.fromAngle(-0.85 + (c.c_seed - 0.5) * 2.2);
    var anc_s = ph_off % n1;
    var best_d: f32 = -2.0;
    for (0..n1) |idx| {
        if (c.arch_id == 3 and c.in1[idx].dist(c.pit_crane) < 4.2) continue;
        const dp = segOut(c.in1, idx).dot(pref);
        if (dp > best_d) {
            best_d = dp;
            anc_s = idx;
        }
    }
    const ns: usize = if (n1 >= ac.n_hi_thresh) ac.n_hi else ac.n_lo;
    const tot_m = total_p * (ac.frac_base + ac.frac_rand * c.c_seed2) * (0.45 + 0.55 * scale);
    var cnt: usize = 0;
    for (0..ns) |bi| {
        const ss = (anc_s + (bi * n1) / @max(ns, 1)) % n1;
        const w: f32 = if (ns == 2 and ac.asym_slots) (if (bi == 0) @as(f32, 0.62) else 0.38) else 1.0 / @as(f32, @floatFromInt(ns));
        var sp: usize = 0;
        var acc: f32 = 0;
        while (sp < @max(@as(usize, 1), n1 / 2)) {
            const sg = (ss + sp) % n1;
            if (c.is_breach[sg] or c.is_breach[(sg + 1) % n1] or c.is_breach[(sg + 2) % n1] or (sp == 0 and c.is_breach[(ss + n1 - 1) % n1]) or (c.arch_id == 3 and c.in1[sg].dist(c.pit_crane) < 3.6)) break;
            acc += c.seg_lens[sg];
            sp += 1;
            if (acc >= tot_m * w) break;
        }
        if (sp == 0) continue;
        const br = hash1(@as(f32, @floatFromInt(bi)) * 5.1, c.c_seed * 13.7, c.cfg.seed +% 89);
        for (0..sp) |k| {
            const sg = (ss + k) % n1;
            c.is_breach[sg] = true;
            const sj = hash1(@as(f32, @floatFromInt(sg)) * 3.7, br, 97);
            const ys = @max(c.y_plinth + 0.03, c.avg_floor + if (c.arch_id == 3) @max(c.cfg.ruin_plinth_h + 0.58, h_lo * (if ((k == 0 or k + 1 == sp) and sp >= 3) @as(f32, 0.72) else 0.54) + 0.26 * sj) else if ((k == 0 or k + 1 == sp) and sp >= 3) 0.66 + 0.26 * sj else 0.44 + 0.20 * sj);
            c.y_a[sg] = ys;
            c.y_b[sg] = ys;
        }
        const ps = (ss + n1 - 1) % n1;
        const nxs = (ss + sp) % n1;
        const es = (ss + sp - 1) % n1;
        if (!c.is_breach[ps]) c.y_b[ps] = @max(c.y_a[ss] + 0.62, c.y_a[ps] - (0.38 + 0.36 * br));
        if (!c.is_breach[nxs]) c.y_a[nxs] = @max(c.y_b[es] + 0.62, c.y_b[nxs] - (0.36 + 0.34 * (1.0 - br)));
        if (cnt < buf.len) {
            buf[cnt] = .{ .start_seg = ss, .end_seg = es, .len_segs = sp };
            cnt += 1;
        }
    }
    return cnt;
}

fn emitHollowWalls(c: *RuinCtx, sh_buf: *[20]ShearFace) !usize {
    const n1 = c.in1.len;
    var n_sh: usize = 0;
    var u_acc: f32 = 0;
    var u_fl: f32 = 0;
    for (0..n1) |idx| {
        const nxt = (idx + 1) % n1;
        const sl = c.seg_lens[idx];
        if (sl < 1e-4) continue;
        const side = ruinSide(if (c.is_breach[idx] or (((idx / 2) & 1) == 1 and c.arch_id != 3)) s_wall_dark else s_wall_outer, @max(segYt(c, idx) - (c.y_plinth - 0.06), 0.35));
        const du = sl / side.u_scale;
        const dfl = sl / 1.8;
        const yib = @min(c.y_deck - 0.08, c.y_plinth - 0.04);
        try ops.addWallStrip(c.m, c.in1[idx], c.in1[nxt], c.y_plinth - 0.06, c.y_plinth - 0.06, c.y_a[idx], c.y_b[idx], u_acc, u_acc + du, side.surf);
        if (c.in1[nxt].sub(c.in1[idx]).dot(c.in_shell[nxt].sub(c.in_shell[idx])) > 0.015) try ops.addWallStrip(c.m, c.in_shell[nxt], c.in_shell[idx], yib, yib, c.y_b[idx], c.y_a[idx], if (c.is_breach[idx]) u_acc else u_fl, if (c.is_breach[idx]) u_acc + du else u_fl + dfl, if (c.is_breach[idx]) s_wall_dark else s_flute);
        try emitCapOrTri(c.m, c.in1[idx], c.in1[nxt], c.in_shell[idx], c.in_shell[nxt], c.y_a[idx], c.y_b[idx], c.y_a[idx], c.y_b[idx], u_acc, u_acc + du, 0.015, if (c.is_breach[idx]) s_slab_edge else s_wall_cap);
        u_fl += dfl;
        const dh = c.y_b[(idx + n1 - 1) % n1] - c.y_a[idx];
        if (@abs(dh) > 0.035) {
            const ylo = @min(c.y_b[(idx + n1 - 1) % n1], c.y_a[idx]) - 0.025;
            const yhi = @max(c.y_b[(idx + n1 - 1) % n1], c.y_a[idx]);
            try ops.addSimQuad(c.m, if (dh > 0.0) c.in1[idx] else c.in_shell[idx], ylo, if (dh > 0.0) c.in_shell[idx] else c.in1[idx], ylo, if (dh > 0.0) c.in_shell[idx] else c.in1[idx], yhi, if (dh > 0.0) c.in1[idx] else c.in_shell[idx], yhi, s_slab_edge);
            if (@abs(dh) > 0.58 and n_sh < sh_buf.len) {
                if (ops.segFrame(sim3(c.in1[idx], ylo), sim3(c.in_shell[idx], ylo), y_up, 0.22)) |f| {
                    sh_buf[n_sh] = .{ .vert_idx = idx, .sim_mid = c.in1[idx].lerp(c.in_shell[idx], 0.5), .y_lo = ylo + 0.025, .y_hi = yhi, .out_dir = if (dh > 0.0) f.right else f.right.mul(-1.0), .side_dir = f.fwd, .width = f.len, .forward_drop = dh > 0.0 };
                    for (c.breaches) |*br| {
                        if (idx == br.start_seg and dh > 0.0) br.face_a = sh_buf[n_sh];
                        if (idx == (br.end_seg + 1) % n1 and dh < 0.0) br.face_b = sh_buf[n_sh];
                    }
                    n_sh += 1;
                }
            }
        }
        u_acc += du;
    }
    return n_sh;
}

fn addVariableWallMassing(c: *RuinCtx) !void {
    var bastions: usize = 0;
    var buttresses: usize = 0;
    for (0..c.in1.len) |idx| {
        const slen = c.seg_lens[idx];
        if (c.is_breach[idx] or slen < 0.95) continue;
        const nxt = (idx + 1) % c.in1.len;
        const mid = segMid(c.in1, idx);
        const yt = segYt(c, idx);
        if ((c.arch_id == 3 and mid.dist(c.pit_crane) < 3.6) or yt < c.y_plinth + 0.85) continue;
        const n_in = contour.leftNormal(c.in1[idx], c.in1[nxt]);
        const hm = hash1(@as(f32, @floatFromInt(idx)) * 3.7, c.c_seed * 17.1, 907);
        if (bastions < 3 and slen >= 1.25 and hm < 0.42) {
            const dep = 1.05 + 0.27 * hm;
            const cs = mid.add(n_in.mul(dep * 0.5 - 0.22));
            if (T.wall(mid.add(n_in.mul(dep * 0.80))) < -0.45 and !blocksMount(c.mount, cs, null, -0.35)) {
                const bw = std.math.clamp(slen * 0.82, 1.05, 2.65);
                const bh = (yt + 0.28) - (c.y_plinth - 0.04);
                const ax = s2w(c.in1[nxt].sub(c.in1[idx]).norm()).norm();
                const pos = sim3(cs, c.y_plinth - 0.04 + bh * 0.5);
                try ops.addOrientedBox(c.m, pos, ax, y_up, ax.cross(y_up).norm(), v3(bw * 0.5, bh * 0.5, dep * 0.5), s_wall_outer, s_wall_cap, false);
                try ops.addOrientedBox(c.m, pos.add(v3(0, bh * 0.5 + 0.11, 0)), ax, y_up, ax.cross(y_up).norm(), v3(bw * 0.36, 0.12, dep * 0.38), s_wall_cap, s_slab_top, false);
                bastions += 1;
                continue;
            }
        }
        if (buttresses < 6 and hm > 0.46 and c.arch_id != 3) {
            const no = n_in.mul(-1.0);
            try bm(c.m, sim3(mid.add(no.mul(0.30)), c.y_plinth - 0.06), sim3(mid.add(no.mul(0.06)), yt - 0.10), 0.56, 0.44, s_wall_cap);
            buttresses += 1;
        }
    }
}

fn buildFactoryHall(c: *RuinCtx) !void {
    const n1 = c.in1.len;
    var bmids: [4]Vec3 = undefined;
    var bdirs: [4]Vec3 = undefined;
    var nb: usize = 0;
    if (c.cfg.ruin_beam_density > 0.08) {
        const want: usize = @min(@as(usize, 4), @max(@as(usize, 2), @as(usize, @intFromFloat(@round(c.cfg.ruin_beam_density * 3.8)))));
        const si: usize = @intFromFloat(@floor(c.c_seed * @as(f32, @floatFromInt(n1))));
        var step: usize = 0;
        while (step < n1 and nb < want) : (step += 1) {
            const ia = (si + step * 2) % n1;
            const ib = (ia + n1 / 2) % n1;
            if (c.is_breach[ia] and c.is_breach[ib]) continue;
            const pa = c.in_shell[ia];
            const pb = c.in_shell[ib];
            const sp = pa.dist(pb);
            const mw = sim3(pa.lerp(pb, 0.5), c.y_deck);
            if (sp < 1.9 or sp > 11.8 or !isSpanInside(pa, pb, -0.32) or blocksMount(c.mount, pa, pb, 0.0) or for (bmids[0..nb]) |pm| {
                if ((pm.x - mw.x) * (pm.x - mw.x) + (pm.z - mw.z) * (pm.z - mw.z) < 1.35 * 1.35) break true;
            } else false) continue;
            const ha = @min(c.y_a[ia], c.y_b[ia]);
            const hb = @min(c.y_a[ib], c.y_b[ib]);
            const col = c.is_breach[ia] or c.is_breach[ib] or ((nb == want - 1) and (c.c_seed2 > 0.30));
            const p0 = sim3(pa, if (!c.is_breach[ia]) @max(c.y_deck + 1.15, ha - 0.24) else c.y_deck + 0.18);
            const p1 = sim3(pb, if (!col) @max(c.y_deck + 1.10, @min(ha, hb) - 0.22) else if (!c.is_breach[ib] and c.is_breach[ia]) @max(c.y_deck + 1.15, @max(ha, hb) - 0.24) else c.y_deck + 0.16);
            try ibm(c.m, p0, p1, 0.26, 0.34, 0.046, s_steel);
            if (!c.is_breach[ia]) try ops.addBeam(c.m, sim3(pa, c.y_deck - 0.05), p0, 0.20, 0.24, v3(1, 0, 0), s_steel_dk);
            if (!c.is_breach[ib] and !col) try ops.addBeam(c.m, sim3(pb, c.y_deck - 0.05), p1, 0.20, 0.24, v3(1, 0, 0), s_steel_dk);
            bmids[nb] = lerp3(p0, p1, 0.5);
            bdirs[nb] = p1.sub(p0).norm();
            nb += 1;
        }
        if (nb >= 2) for (0..nb - 1) |bi| if (bmids[bi].dist(bmids[bi + 1]) > 1.0 and bmids[bi].dist(bmids[bi + 1]) < 5.8) {
            const off = bdirs[bi].mul(0.60);
            try bm(c.m, bmids[bi].add(off), bmids[bi + 1].add(off), 0.14, 0.16, s_steel_dk);
            try bm(c.m, bmids[bi].sub(off), bmids[bi + 1].sub(off), 0.14, 0.16, s_steel_dk);
        };
    }
    if (c.cfg.ruin_slab_density > 0.10 and c.anchor != null) {
        const max_s: usize = if (c.cfg.ruin_slab_density > 0.50) 2 else 1;
        var sd: usize = 0;
        var lw: ?Vec2 = null;
        for (0..n1) |idx| {
            if (sd >= max_s) break;
            const si = (idx + @as(usize, @intFromFloat(@floor(c.c_seed2 * @as(f32, @floatFromInt(n1)))))) % n1;
            if (c.is_breach[si] or c.y_a[si] < c.y_deck + 1.15) continue;
            const pw = c.in1[si].lerp(c.in_shell[si], 0.50);
            if (lw) |l| if (pw.dist(l) < 3.2) continue;
            const ti = c.anchor.?.sub(pw);
            const di = ti.len();
            if (di < 1.8 or di > 7.2) continue;
            const slen = std.math.clamp(di * 0.96, 2.5, 4.4);
            const d2 = ti.mul(1.0 / di);
            const plo = pw.add(d2.mul(slen));
            if (T.wall(plo) > -0.40 or !isSpanInside(pw, plo, -0.32) or blocksMount(c.mount, pw, plo, 0.0)) continue;
            const dy = std.math.clamp(slen * @tan((15.0 + 12.0 * hash1(@as(f32, @floatFromInt(si)), c.c_seed, 809)) * std.math.pi / 180.0), 0.78, c.y_a[si] - c.y_deck - 0.10);
            const yh = @min(c.y_a[si] - 0.06, c.y_deck + dy + 0.16);
            const sw = std.math.clamp(1.85 + 0.95 * hash1(c.c_seed2, @as(f32, @floatFromInt(si)), 823), 1.80, 2.85);
            const s2 = Vec2.init(-d2.y, d2.x);
            const ms = pw.lerp(plo, 0.55);
            if (T.wall(ms.add(s2.mul(sw * 0.46))) > -0.22 or T.wall(ms.sub(s2.mul(sw * 0.46))) > -0.22) continue;
            try addPrecastRoofSlab(c.m, sim3(pw, yh), sim3(plo, @max(c.y_deck + 0.12, yh - dy)), sw, 0.24, c.cfg.ruin_rebar_density > 0.35, c.c_seed + @as(f32, @floatFromInt(sd)) * 3.1);
            lw = pw;
            sd += 1;
        }
    }
    if (c.anchor) |anc| {
        if (!blocksMount(c.mount, anc, null, 0.0)) {
            const vm = c.m.verts.items.len;
            try ops.addBoxes(c.m, &.{ ops.bx(0, 0.14, 0, 1.24, 0.14, 0.92, s_wall_dark, s_wall_cap, 0), ops.bx(-0.36, 0.58, 0, 0.62, 0.34, 0.62, s_tech, s_steel_dk, 0), ops.bx(-0.36, 0.58, 0.63, 0.46, 0.24, 0.03, s_flute, s_steel, 0) });
            try ops.addCyls(c.m, .{ .x = 0.50, .y = 0.0 }, &.{ ops.cy(0, 0, 0.26, 1.04, 0.46, 0.42, 8, 0.05, s_flute, s_steel), ops.cy(0, 0, 1.02, 1.28, 0.26, 0.24, 6, 0.03, s_tech_mid, s_steel_dk) });
            try ops.addPipe(c.m, &.{ v3(0.50, 0.76, 0.34), v3(0.50, 0.76, 0.80), v3(0.84, 0.48, 0.80) }, 0.14, 5, 2, s_pipe);
            finishProp(c.m, vm, sim3(anc, c.y_deck), c.c_seed * std.math.tau, 0.35, 0.72);
        }
        try addInteriorMicroProps(c, anc, 0);
    }
}

fn buildConduitBunker(c: *RuinCtx) !void {
    const n1 = c.in1.len;
    var best_seg: ?usize = null;
    var best_h: f32 = 0;
    for (0..n1) |idx| if (!c.is_breach[idx] and c.in_shell[idx].dist(c.in_shell[(idx + 1) % n1]) >= 1.7 and @min(c.y_a[idx], c.y_b[idx]) > best_h) {
        best_h = @min(c.y_a[idx], c.y_b[idx]);
        best_seg = idx;
    };
    if (best_seg) |bs| {
        const nxt = (bs + 1) % n1;
        const tang = c.in1[nxt].sub(c.in1[bs]).norm();
        const hh = std.math.clamp(best_h - c.y_deck - 0.26, 1.05, 1.80);
        const hw: f32 = 1.42;
        try ops.xformBoxes(c.m, segMid(c.in_shell, bs).add(contour.leftNormal(c.in1[bs], c.in1[nxt]).mul(0.06)), c.y_deck, std.math.atan2(tang.y, tang.x), &.{ ops.bx(0, hh + 0.14, -0.05, hw * 0.64, 0.16, 0.24, s_wall_cap, null, 0), ops.bx(-hw * 0.54, hh * 0.5, -0.03, 0.16, hh * 0.52, 0.22, s_steel_dk, s_steel, 0), ops.bx(hw * 0.54, hh * 0.5, -0.03, 0.16, hh * 0.52, 0.22, s_steel_dk, s_steel, 0), ops.bx(0, hh * 0.5, 0.04, hw * 0.44, hh * 0.48, 0.10, s_tech, null, 0), ops.bx(0, hh * 0.34, -0.04, hw * 0.42, 0.07, 0.05, s_steel, null, 0), ops.bx(0, hh * 0.68, -0.04, hw * 0.42, 0.07, 0.05, s_steel, null, 0), ops.bx(0, 0.07, -0.18, hw * 0.60, 0.07, 0.20, s_wall_dark, s_wall_cap, 0), ops.bx(hw * 0.78, hh * 0.46, -0.08, 0.15, 0.26, 0.12, s_tech_mid, s_steel, 0) });
    }
    if (c.cfg.ruin_pipe_density > 0.08) {
        const np: usize = if (c.cfg.ruin_pipe_density > 0.60 and c.c_seed > 0.30) 3 else 2;
        const ex = if (c.breaches.len > 0) (c.breaches[0].start_seg + c.breaches[0].len_segs / 2) % n1 else @as(usize, @intFromFloat(@floor(c.c_seed * @as(f32, @floatFromInt(n1))))) % n1;
        const ps = c.in_shell[(ex + n1 / 2) % n1];
        const pe = c.in1[ex].lerp(c.in_shell[ex], 0.24);
        const pm = c.anchor orelse ps.lerp(pe, 0.5);
        if (ps.dist(pe) > 1.8 and isSpanInside(ps, pm, -0.30) and isSpanInside(pm, pe, -0.22) and !blocksMount(c.mount, ps, pm, 0.0) and !blocksMount(c.mount, pm, pe, 0.0)) {
            const rd = pe.sub(ps).norm();
            for (0..np) |pi| {
                const off = Vec2.init(-rd.y, rd.x).mul((@as(f32, @floatFromInt(pi)) - @as(f32, @floatFromInt(np - 1)) * 0.5) * 0.62);
                const yr = c.y_deck + 0.38 + @as(f32, @floatFromInt(pi & 1)) * 0.16;
                try ops.addPipe(c.m, &.{ sim3(ps.add(off.mul(0.75)), yr + 0.20), sim3(ps.lerp(pm, 0.55).add(off), yr), sim3(pm.lerp(pe, 0.45).add(off), yr - 0.04), sim3(pe.add(off.mul(0.85)), yr - 0.14) }, if (pi == 0) 0.28 else 0.22, 5, 2, if ((pi & 1) == 0) s_pipe else s_pipe_dk);
            }
            const sw = @as(f32, @floatFromInt(np)) * 0.62 * 0.55 + 0.26;
            for ([_]f32{ 0.32, 0.68 }) |ts| {
                const sp = ps.lerp(pm, ts * 1.1).lerp(pm.lerp(pe, ts * 0.9), 0.5);
                if (T.wall(sp) <= -0.35) try ops.xformBoxes(c.m, sp, c.y_deck - 0.02, std.math.atan2(rd.y, rd.x), &.{ ops.bx(0, 0.19, 0, 0.24, 0.19, sw, s_wall_dark, s_wall_cap, 0), ops.bx(0, 0.39, 0, 0.28, 0.04, sw * 0.92, s_steel_dk, s_steel, 0) });
            }
        }
    }
    if (c.cfg.ruin_slab_density > 0.30 and c.anchor != null and c.c_seed2 > 0.32) {
        const idx = @as(usize, @intFromFloat(@floor(c.c_seed * @as(f32, @floatFromInt(n1))))) % n1;
        if (!c.is_breach[idx] and c.y_a[idx] > c.y_deck + 1.1) {
            const pw = c.in_shell[idx];
            const plo = pw.add(c.anchor.?.sub(pw).norm().mul(2.35));
            if (T.wall(plo) < -0.45 and !blocksMount(c.mount, pw, plo, 0.0)) try addPrecastRoofSlab(c.m, sim3(pw, c.y_a[idx] - 0.22), sim3(plo, c.y_deck + 0.12), 1.75, 0.22, true, c.c_seed2);
        }
    }
    if (c.anchor) |anc| try addInteriorMicroProps(c, anc, 1);
}

fn buildViaductRuin(c: *RuinCtx) !void {
    for (0..c.in1.len) |idx| {
        if (c.is_breach[idx] or (idx % 2 != 0) or c.seg_lens[idx] < 0.85) continue;
        const mid = segMid(c.in1, idx);
        const no = segOut(c.in1, idx);
        const yt = segYt(c, idx);
        try bm(c.m, sim3(mid.add(no.mul(0.24)), yt + 0.08), sim3(segMid(c.in_shell, idx).sub(no.mul(0.20)), yt + 0.08), 0.72, 0.26, s_wall_cap);
        try ops.addBeam(c.m, sim3(mid.add(no.mul(0.18)), c.y_plinth - 0.04), sim3(mid.add(no.mul(0.18)), yt + 0.08), 0.52, 0.34, s2w(no).norm(), s_wall_cap);
    }
    if (c.cfg.ruin_beam_density > 0.10) {
        var stubs: usize = 0;
        for (c.shears) |sw| {
            if (stubs >= 3 or sw.y_hi - sw.y_lo < 0.80) continue;
            const hr = hash1(sw.sim_mid.x, sw.sim_mid.y, c.cfg.seed +% 193);
            if (hr > c.cfg.ruin_beam_density) continue;
            const yg = sw.y_hi - 0.32;
            const g1 = sim3(sw.sim_mid, yg - 0.16 - 0.22 * hr).add(sw.out_dir.mul(1.05 + 0.65 * hr));
            if (T.wall(Vec2.init(g1.x, -g1.z)) > 0.18) continue;
            try ibm(c.m, sim3(sw.sim_mid, yg).sub(sw.out_dir.mul(0.15)), g1, 0.26, 0.32, 0.045, s_steel);
            stubs += 1;
        }
    }
    if (c.anchor) |anc| {
        for (0..if (c.cfg.ruin_slab_density > 0.40) @as(usize, 3) else 2) |pi| {
            const ang = c.c_seed * std.math.tau + @as(f32, @floatFromInt(pi)) * 2.15;
            const pc = anc.add(Vec2.fromAngle(ang).mul(if (pi == 0) 0.15 else 1.25 + 0.55 * @as(f32, @floatFromInt(pi))));
            if (T.wall(pc) > -0.55) continue;
            const d2 = Vec2.fromAngle(ang + 0.65);
            const pa = pc.sub(d2.mul(1.25));
            const pb = pc.add(d2.mul(1.25));
            if (T.wall(pa) > -0.30 or T.wall(pb) > -0.30 or blocksMount(c.mount, pa, pb, 0.0)) continue;
            try addPrecastRoofSlab(c.m, sim3(pa, c.y_deck + 0.36 + 0.44 * hash1(@as(f32, @floatFromInt(pi)) * 3.1, c.c_seed2, 227)), sim3(pb, c.y_deck + 0.08), 1.55 + 0.55 * hash1(c.c_seed, @as(f32, @floatFromInt(pi)), 239), 0.20, pi == 0 and c.cfg.ruin_rebar_density > 0.30, c.c_seed + @as(f32, @floatFromInt(pi)) * 4.3);
        }
        if (c.cfg.ruin_rubble_density > 0.15 and !blocksMount(c.mount, anc, null, 0.0)) try addSculpturalRubble(c.m, sim3(anc, c.y_deck), v3(1, 0, 0), v3(0, 0, 1), 1.40, 3, true, c.c_seed2 * 9.7);
        try addInteriorMicroProps(c, anc, 2);
    }
    try addBreachRebarAndCables(c, 6, c.c_seed + 3.9);
    if (c.cfg.ruin_cable_density > 0.25 and c.anchor != null and c.shears.len > 0) {
        const sw = c.shears[0];
        const ptop = sim3(sw.sim_mid, sw.y_hi - 0.36).add(sw.out_dir.mul(0.20));
        const psp = sw.sim_mid.lerp(c.anchor.?, 0.62);
        if (T.wall(psp) < -0.35 and !blocksMount(c.mount, sw.sim_mid, psp, 0.0)) {
            const pbot = sim3(psp, c.y_deck + 0.10);
            if (ptop.dist(pbot) > 1.2 and ptop.dist(pbot) < 7.5) try addCableBundle(c.m, ptop, pbot, 5, 0.58, 0.30, c.c_seed2 + 5.1);
        }
    }
}

fn buildPitFortification(c: *RuinCtx) !void {
    var cat: [16]Vec3 = undefined;
    var n_cat: usize = 0;
    for (0..c.in1.len) |idx| {
        const nxt = (idx + 1) % c.in1.len;
        const sl = c.seg_lens[idx];
        if (sl < 0.65) continue;
        const mid = segMid(c.in1, idx);
        const no = segOut(c.in1, idx);
        const pd = no.dot(c.pit_center.sub(mid).norm());
        const yt = segYt(c, idx);
        const nc = mid.dist(c.pit_crane) < 3.5;
        if (pd > 0.20) {
            const bh = c.y_plinth + 0.62;
            const off = no.mul(0.22);
            try bm(c.m, sim3(c.in1[idx].add(off), c.y_plinth + 0.28), sim3(c.in1[nxt].add(off), c.y_plinth + 0.28), 0.36, 0.58, s_wall_cap);
            if (!c.is_breach[idx] and yt > bh + 0.85) {
                try bm(c.m, sim3(c.in1[idx].add(no.mul(0.05)), (bh + yt) * 0.5), sim3(c.in1[nxt].add(no.mul(0.05)), (bh + yt) * 0.5), 0.14, (yt - bh) * 0.64, s_flute);
                if ((idx & 1) == 0) try ops.addBeam(c.m, sim3(c.in1[idx].add(no.mul(0.10)), bh), sim3(c.in1[idx].add(no.mul(0.10)), yt + 0.08), 0.24, 0.24, s2w(no).norm(), s_steel_dk);
            }
            if (n_cat < cat.len and yt > c.avg_floor + 1.95 and !c.is_breach[idx]) {
                cat[n_cat] = sim3(mid.add(no.mul(0.18)), c.avg_floor + 1.62);
                n_cat += 1;
            }
        } else if (pd < -0.12 and !c.is_breach[idx] and !nc and (idx % 2) == 0 and yt > c.y_plinth + 1.00) {
            try bm(c.m, sim3(mid.add(no.mul(0.32)), c.y_plinth - 0.06), sim3(mid.add(no.mul(0.04)), yt - 0.14), 0.56, 0.48, s_wall_outer);
        }
        if (!c.is_breach[idx] and !nc and (idx % 3 == 1) and sl > 1.0) try bm(c.m, sim3(c.in1[idx].lerp(c.in_shell[idx], 0.5), c.y_a[idx] + 0.12), sim3(c.in1[nxt].lerp(c.in_shell[nxt], 0.5), c.y_b[idx] + 0.12), 0.46, 0.22, s_wall_cap);
    }
    if (n_cat >= 2) for (0..n_cat - 1) |ci| {
        const d = cat[ci].dist(cat[ci + 1]);
        if (d < 0.7 or d > 4.2) continue;
        try ibm(c.m, cat[ci], cat[ci + 1], 0.26, 0.16, 0.032, s_steel);
        try triRod(c.m, cat[ci].add(v3(0, 0.46, 0)), cat[ci + 1].add(v3(0, 0.46, 0)), 0.022, s_steel_dk);
        try triRod(c.m, cat[ci], cat[ci].add(v3(0, 0.48, 0)), 0.022, s_steel_dk);
        if (c.cfg.ruin_pipe_density > 0.15) try ops.addPipe(c.m, &.{ cat[ci].sub(v3(0, 0.34, 0)), cat[ci + 1].sub(v3(0, 0.34, 0)) }, 0.16, 5, 2, s_pipe_dk);
    };
}

fn buildCompactRuin(gpa: std.mem.Allocator, m: *CadMesh, pts: []const Vec2, centroid: Vec2, avg_floor: f32, y_plinth: f32, cs1: f32, cs2: f32, cfg: params.MapArch) !void {
    const n = pts.len;
    if (n < 3) return;
    var paf = pts[0];
    var pbf = pts[n / 2];
    var md2: f32 = -1;
    for (0..n) |ia| for (ia + 1..n) |ib| {
        const d2 = pts[ia].sub(pts[ib]).dot(pts[ia].sub(pts[ib]));
        if (d2 > md2) {
            md2 = d2;
            paf = pts[ia];
            pbf = pts[ib];
        }
    };
    const span_len = @max(@sqrt(md2), 1.0);
    const maj = pbf.sub(paf).norm();
    const min = Vec2.init(-maj.y, maj.x);
    const yaw = std.math.atan2(maj.y, maj.x);
    var mnw: f32 = 1e9;
    var mxw: f32 = -1e9;
    for (pts) |p| {
        const d = p.sub(centroid).dot(min);
        mnw = @min(mnw, d);
        mxw = @max(mxw, d);
    }
    const y_sill = y_plinth + 0.14 + 0.12 * cs1;
    try ops.simExtrude(gpa, m, pts, y_plinth - 0.04, y_sill, s_wall_dark, s_deck_top);
    const y_pa = @max(avg_floor + std.math.clamp(cfg.ruin_wall_h_min * (0.95 + 0.55 * cs2), 1.55, cfg.ruin_wall_h_max * 0.90), y_sill + 0.90);
    const pal = std.math.clamp(span_len * 0.32, 0.95, 2.75);
    const pw = std.math.clamp(std.math.clamp(mxw - mnw, 0.75, 4.2) * 0.68, 0.60, 1.95);
    const sa = if (T.wall(paf.lerp(centroid, 0.42)) < -0.22) paf.lerp(centroid, 0.42) else centroid.add(maj.mul(-span_len * 0.22));
    try ops.xformBoxes(m, sa, 0.0, yaw, &.{ ops.bx(0, (y_sill + y_pa) * 0.5, 0, pal * 0.5, (y_pa - y_sill) * 0.5 + 0.04, pw * 0.5, s_wall_outer, s_wall_cap, 0), ops.bx(-pal * 0.14, y_pa + 0.14, 0, pal * 0.34, 0.16, pw * 0.44, s_wall_cap, s_slab_top, 0), ops.bx(0.05, (y_sill + y_pa) * 0.5 - 0.08, 0, pal * 0.32, (y_pa - y_sill) * 0.36, pw * 0.54, s_flute, s_steel_dk, 0) });
    const eb = pbf.lerp(centroid, 0.38);
    const have_b = span_len > 4.2 and T.wall(eb) < -0.22;
    const y_pb = @max(y_sill + 0.65, avg_floor + cfg.ruin_wall_h_min * (0.68 + 0.36 * cs1));
    if (have_b) try ops.xformBox(m, eb, 0.0, yaw + 0.08, ops.bx(0, (y_sill + y_pb) * 0.5, 0, std.math.clamp(span_len * 0.24, 0.85, 2.05) * 0.5, (y_pb - y_sill) * 0.5 + 0.04, pw * 0.46, s_wall_dark, s_wall_cap, 0));
    const mbr = if (have_b) sa.lerp(eb, 0.54) else centroid.add(maj.mul(span_len * 0.22));
    if (cfg.ruin_slab_density > 0.15 and T.wall(mbr) < -0.10) try addPrecastRoofSlab(m, sim3(sa.add(maj.mul(pal * 0.22)), y_pa - 0.12), sim3(mbr, y_sill + 0.10), std.math.clamp(pw * 0.98, 0.85, 1.80), 0.18, cfg.ruin_rebar_density > 0.25, cs1);
    if (cfg.ruin_rebar_density > 0.15) try addRebarCage(m, sim3(sa.add(maj.mul(pal * 0.50)), y_sill + 0.08), s2w(maj).norm(), s2w(min).norm(), pw * 0.86, @max(y_pa - y_sill - 0.06, 0.55), cs1 + cs2);
    const bs = if (have_b) sa.lerp(eb, 0.65) else centroid.add(maj.mul(span_len * 0.20));
    if (T.wall(bs) < -0.16) {
        try ops.xformBoxes(m, bs, y_sill - 0.02, yaw + 0.14, &.{ ops.bx(0, 0.28, 0, 0.38, 0.28, 0.30, s_tech, s_steel_dk, 0), ops.bx(0.18, 0.28, 0, 0.18, 0.16, 0.32, s_steel, null, 0) });
        const tb = if (have_b) eb else bs;
        const ty = if (have_b) y_pb - 0.24 else y_sill + 0.42;
        if (cs1 > 0.45 and cfg.ruin_beam_density > 0.15) try ibm(m, sim3(sa, y_pa - 0.24), sim3(tb, ty), 0.22, 0.26, 0.04, s_steel) else if (cfg.ruin_pipe_density > 0.15) try ops.addPipe(m, &.{ sim3(sa, y_sill + 0.42), sim3(tb, y_sill + 0.34) }, 0.18, 5, 2, s_pipe);
        if (cfg.ruin_cable_density > 0.25 and sim3(sa.add(maj.mul(pal * 0.46)), y_pa - 0.30).dist(sim3(tb, ty)) > 0.70 and sim3(sa.add(maj.mul(pal * 0.46)), y_pa - 0.30).dist(sim3(tb, ty)) < 8.5) try addCableBundle(m, sim3(sa.add(maj.mul(pal * 0.46)), y_pa - 0.30), sim3(tb, ty), 3, 0.34, 0.18, cs2 * 5.3);
    }
    if (cfg.ruin_rubble_density > 0.18) {
        if (T.wall(mbr) < -0.15) try addSculpturalRubble(m, sim3(mbr, y_sill), s2w(min).norm(), s2w(maj).norm(), 0.45, 2, true, cs1 * 4.3);
        const no = segOut(pts, 0);
        try addSculpturalRubble(m, sim3(segMid(pts, 0).add(no.mul(0.12)), avg_floor), s2w(no).norm(), s2w(pts[1 % n].sub(pts[0])).norm(), 0.14, 2, false, cs1 * 7.1);
    }
}

fn addBreachAndShoulderRubble(c: *RuinCtx) !void {
    const n1 = c.in1.len;
    for (c.breaches, 0..) |br, bi| {
        const ms = (br.start_seg + br.len_segs / 2) % n1;
        try addSculpturalRubble(c.m, sim3(segMid(c.in1, ms).lerp(segMid(c.in_shell, ms), 0.72), @min(c.y_deck, c.y_plinth + 0.06)), s2w(segOut(c.in1, ms)).norm().mul(-1.0), s2w(c.in1[(ms + 1) % n1].sub(c.in1[ms])).norm(), 0.55, 3, true, c.c_seed + @as(f32, @floatFromInt(bi)) * 4.7);
    }
    var sh: usize = 0;
    for (0..n1) |idx| {
        if (sh >= 4) break;
        const nxt = (idx + 1) % n1;
        if (!((!c.is_breach[idx] and (c.is_breach[nxt] or c.is_breach[(idx + n1 - 1) % n1])) or c.is_breach[idx])) continue;
        const hr = hash1(@as(f32, @floatFromInt(idx)) * 2.9, c.c_seed * 17.3, c.cfg.seed +% 313);
        if (hr > c.cfg.ruin_rubble_density) continue;
        const no = segOut(c.in1, idx);
        try addSculpturalRubble(c.m, sim3(segMid(c.in1, idx).add(no.mul(0.40)), c.avg_floor), s2w(no).norm(), s2w(c.in1[nxt].sub(c.in1[idx])).norm(), 0.15, 2, false, hr + c.c_seed);
        sh += 1;
    }
}

fn addBreachRebarAndCables(c: *RuinCtx, cable_count: usize, seed: f32) !void {
    var cages: usize = 0;
    const mc: usize = if (cable_count >= 5) 4 else 3;
    for (c.shears, 0..) |sw, idx| {
        const fh = sw.y_hi - sw.y_lo;
        if (fh < 0.55) continue;
        const ss = seed + @as(f32, @floatFromInt(idx)) * 2.9;
        if (idx < 4 and fh >= 0.72 and sw.width >= 0.28) {
            const h0 = hash1(sw.sim_mid.x * 1.9 + ss * 7.3, sw.sim_mid.y * 2.3, 641);
            const h1 = hash1(sw.sim_mid.y * 3.1 + ss * 5.1, sw.sim_mid.x * 1.7, 757);
            const ax = sw.out_dir;
            const az = ax.cross(y_up).norm();
            const s1o = 0.26 + 0.18 * h0;
            const s1h = fh * (0.30 + 0.12 * h1);
            try ops.addOrientedBox(c.m, sim3(sw.sim_mid, sw.y_lo + s1h * 0.5 - 0.02).add(ax.mul(s1o * 0.45)), ax, y_up, az, v3(s1o * 0.55, s1h * 0.5, sw.width * (0.74 + 0.10 * h0) * 0.5), s_slab_edge, s_rubble, false);
            try ops.addOrientedBox(c.m, sim3(sw.sim_mid, sw.y_lo + s1h * 0.85 + (fh * (0.32 + 0.10 * h0)) * 0.5).add(ax.mul((0.14 + 0.14 * h1) * 0.45)).add(sw.side_dir.mul((if (h0 > 0.5) @as(f32, 1.0) else -1.0) * sw.width * 0.14)), ax, y_up, az, v3((0.14 + 0.14 * h1) * 0.55, (fh * (0.32 + 0.10 * h0)) * 0.5, sw.width * 0.26), s_wall_dark, s_slab_edge, false);
            const ns: usize = if (sw.width >= 0.56) 3 else 2;
            for (0..ns) |si| {
                const hs = hash1(@as(f32, @floatFromInt(si)) * 4.3 + ss * 9.1, sw.width, 863);
                const pin = sim3(sw.sim_mid, sw.y_hi - 0.36 + (hs - 0.5) * 0.14).add(sw.side_dir.mul((if (ns == 1) 0.0 else (@as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(ns - 1)) - 0.5)) * sw.width * 0.44)).sub(ax.mul(0.08));
                try triRod(c.m, pin, pin.add(ax.mul(0.28 + 0.14 * hs)), 0.068 + 0.022 * hs, if ((si & 1) == 0) s_steel_dk else s_pipe_dk);
            }
        }
        if (c.cfg.ruin_rebar_density > 0.10 and cages < mc) {
            if (idx > 1 and hash1(@as(f32, @floatFromInt(idx)) * 3.7, seed * 11.3, c.cfg.seed +% 251) > c.cfg.ruin_rebar_density) continue;
            try addRebarCage(c.m, sim3(sw.sim_mid, sw.y_lo), sw.out_dir, sw.side_dir, sw.width, fh, ss);
            cages += 1;
        }
    }
    if (c.cfg.ruin_cable_density <= 0.10) return;
    var bdl: usize = 0;
    const mb: usize = if (cable_count >= 5) 3 else 2;
    for (c.breaches, 0..) |br, bi| {
        if (bdl >= mb) break;
        const hr = hash1(@as(f32, @floatFromInt(bi)) * 5.3, seed * 7.1, c.cfg.seed +% 283);
        if (bi > 0 and hr > c.cfg.ruin_cable_density) continue;
        const fa = br.face_a orelse continue;
        const pa = sim3(fa.sim_mid, fa.y_hi - 0.36).add(fa.out_dir.mul(0.22));
        if (br.face_b) |fb| {
            const pb = sim3(fb.sim_mid, fb.y_hi - 0.36).add(fb.out_dir.mul(0.22));
            const sp = pa.dist(pb);
            if (sp > 0.95 and sp < 11.8 and !blocksMount(c.mount, fa.sim_mid, fb.sim_mid, -0.45)) {
                try addCableBundle(c.m, pa, pb, cable_count, std.math.clamp(sp * (0.16 + 0.08 * hr), 0.34, 1.25), 0.30, seed + @as(f32, @floatFromInt(bi)) * 4.1);
                bdl += 1;
                continue;
            }
        }
        if (c.anchor) |anc| {
            const hb = br.face_b != null;
            const pds = fa.sim_mid.lerp(anc, if (hb) 0.45 else 0.55);
            if (!blocksMount(c.mount, fa.sim_mid, pds, 0.0)) {
                const p_drop = sim3(pds, c.y_deck + (if (hb) @as(f32, 0.10) else 0.12));
                if (pa.dist(p_drop) > 1.0 and pa.dist(p_drop) < (if (hb) @as(f32, 7.2) else 6.8)) {
                    try addCableBundle(c.m, pa, p_drop, @max(@as(usize, 4), cable_count - 1), if (hb) 0.48 else 0.46, if (hb) 0.26 else 0.24, seed + (if (hb) @as(f32, 3.1) else 2.3));
                    bdl += 1;
                }
            }
        }
    }
}

fn addInteriorMicroProps(c: *RuinCtx, anc: Vec2, aid: u8) !void {
    var spots: [2]Vec2 = undefined;
    var ns: usize = 0;
    const bang = c.c_seed * std.math.tau + 0.45;
    for (0..6) |ki| {
        if (ns >= 2) break;
        const cand = anc.add(Vec2.fromAngle(bang + @as(f32, @floatFromInt(ki)) * (std.math.tau / 6.0)).mul(if (ki % 2 == 0) @as(f32, 2.05) else 1.55));
        if (T.wall(cand) > -0.52 or blocksMount(c.mount, cand, null, 0.0) or (ns == 1 and cand.dist(spots[0]) < 1.85)) continue;
        spots[ns] = cand;
        ns += 1;
    }
    if (ns == 0) return;
    if (aid == 1) {
        const v0 = c.m.verts.items.len;
        const pos = sim3(spots[0], c.y_deck);
        const h0 = hash1(c.c_seed * 7.1, pos.x, 911);
        try ops.addBoxes(c.m, &.{ ops.bx(0, 0.08, 0, 0.54, 0.08, 0.44, s_steel_dk, s_steel, 0), ops.bx(0, 0.48, 0, 0.28, 0.14, 0.14, s_tech, s_steel_dk, 0) });
        try ops.addPipe(c.m, &.{ v3(-0.34, 0.48, 0), v3(0.34, 0.48, 0) }, 0.44 + 0.06 * h0, 7, 1, s_flute);
        for (0..3) |vi| {
            const a = @as(f32, @floatFromInt(vi)) * (std.math.tau / 3.0) + h0 * 1.4;
            try triRod(c.m, v3(0.24, 0.48, 0), v3(0.24, 0.48 + @sin(a) * 0.38, @cos(a) * 0.38), 0.026, s_steel);
        }
        finishProp(c.m, v0, pos, c.c_seed2 * std.math.tau, 0.28, 0.72);
        if (ns >= 2 and c.cfg.ruin_rubble_density > 0.25) try addSculpturalRubble(c.m, sim3(spots[1], c.y_deck), v3(1, 0, 0), v3(0, 0, 1), 0.70, 2, true, c.c_seed * 6.7);
    } else if (aid == 0) {
        try addCeilingFrag(c.m, sim3(spots[0], c.y_deck), c.c_seed * std.math.tau, c.c_seed2);
        if (ns >= 2) try addTransformer(c.m, sim3(spots[1], c.y_deck), c.c_seed2 * std.math.tau, c.c_seed + 1.3);
    } else {
        try addTransformer(c.m, sim3(spots[0], c.y_deck), c.c_seed * std.math.tau, c.c_seed2 + 2.7);
        if (ns >= 2) try addCeilingFrag(c.m, sim3(spots[1], c.y_deck), c.c_seed2 * std.math.tau, c.c_seed + 4.1);
    }
    if (c.cfg.ruin_rubble_density > 0.20) try addSculpturalRubble(c.m, sim3(spots[0], c.y_deck), v3(1, 0, 0), v3(0, 0, 1), 0.85, 2, false, c.c_seed2 * 11.3);
}

fn addTransformer(m: *CadMesh, pos: Vec3, yaw: f32, seed: f32) !void {
    const v0 = m.verts.items.len;
    const h0 = hash1(seed * 9.3, pos.z, 947);
    try ops.addBoxes(m, &.{ ops.bx(0, 0.08, 0, 0.56, 0.08, 0.46, s_wall_dark, s_wall_cap, 0), ops.bx(0, 0.46, 0, 0.42, 0.32, 0.32, s_tech, s_steel_dk, 0), ops.bx(0, 0.46, 0.36, 0.34, 0.24, 0.06, s_flute, s_steel, 0), ops.bx(0, 0.46, -0.36, 0.34, 0.24, 0.06, s_flute, s_steel, 0) });
    for (0..3) |ii| {
        const xf = (@as(f32, @floatFromInt(ii)) - 1.0) * 0.24;
        const pb = v3(xf, 0.76, 0);
        const pt = if (ii == 2) v3(xf + 0.14, 1.04, 0.12 * (h0 - 0.5)) else v3(xf, 1.08 + 0.06 * @as(f32, @floatFromInt(ii & 1)), 0);
        try triRod(m, pb, pt, 0.042, s_wall_cap);
        const pr = lerp3(pb, pt, 0.52);
        try triRod(m, pr.sub(v3(0, 0.03, 0)), pr.add(v3(0, 0.03, 0)), 0.066, s_steel_dk);
    }
    try triRod(m, v3(0.36, 0.56, 0.12), v3(0.68, 0.08, 0.28), 0.032, s_cable);
    finishProp(m, v0, pos, yaw, 0.28, 0.72);
}

fn addCeilingFrag(m: *CadMesh, pos: Vec3, yaw: f32, seed: f32) !void {
    const v0 = m.verts.items.len;
    const h0 = hash1(seed * 5.9, pos.x, 977);
    const pitch: f32 = 0.30 + 0.16 * h0;
    const ax = v3(@cos(pitch), @sin(pitch), 0).norm();
    const az = v3(0, 0, 1);
    const ay = az.cross(ax).norm();
    const len: f32 = 1.38 + 0.32 * h0;
    const wid: f32 = 0.96 + 0.28 * h0;
    const ctr = v3(0, 0.22 + 0.14 * h0, 0);
    try ops.addOrientedBox(m, ctr, ax, ay, az, v3(len * 0.5, 0.07, wid * 0.5), s_slab_edge, s_slab_top, true);
    for ([_]f32{ -0.32, 0.0, 0.32 }) |zf| {
        const rc = ctr.sub(ay.mul(0.095)).add(az.mul(wid * zf));
        try triRod(m, rc.sub(ax.mul(len * 0.46)), rc.add(ax.mul(len * 0.46)), 0.052, s_flute);
    }
    const ehi = ctr.add(ax.mul(len * 0.48));
    try triRod(m, ehi.add(az.mul(-0.24)), ehi.add(az.mul(-0.24)).add(ax.mul(0.36)).add(v3(0, -0.06, 0)), 0.017, s_rebar);
    try triRod(m, ehi.add(az.mul(0.22)), ehi.add(az.mul(0.26)).add(ax.mul(0.42)).add(v3(0, 0.04, 0)), 0.017, s_rebar_lt);
    finishProp(m, v0, pos, yaw, 0.24, 0.74);
}

fn addPrecastRoofSlab(m: *CadMesh, p_hi: Vec3, p_lo: Vec3, width: f32, thick: f32, with_rebar: bool, seed: f32) !void {
    const d = p_lo.sub(p_hi);
    const len = d.len();
    if (len < 0.65) return;
    const b = ops.basisAz(d.mul(1.0 / len));
    const ctr = lerp3(p_hi, p_lo, 0.5);
    try ops.addOrientedBox(m, ctr, b.ax, b.ay, b.az, v3(len * 0.5, thick * 0.5, width * 0.5), s_slab_edge, s_slab_top, true);
    for ([_]f32{ -0.30, 0.30 }) |zf| try ops.addOrientedBox(m, ctr.sub(b.ay.mul(thick * 0.5 + 0.065)).add(b.az.mul(width * zf)), b.ax, b.ay, b.az, v3(len * 0.45, 0.075, 0.095), s_wall_dark, s_wall_dark, true);
    if (with_rebar) {
        var mr: f32 = 9.0;
        for (0..4) |ri| {
            const hr = hash1(@as(f32, @floatFromInt(ri)) * 4.3, seed * 9.7, 401);
            const zf = (@as(f32, @floatFromInt(ri)) / 3.0 - 0.5) * (width * 0.78);
            const r = 0.34 + 0.36 * hr;
            mr = @min(mr, r);
            try triRod(m, p_hi.add(b.az.mul(zf)).add(b.ax.mul(0.08)), p_hi.add(b.az.mul(zf + (hr - 0.5) * 0.08)).sub(b.ax.mul(r)).add(b.ay.mul((hr - 0.42) * 0.14)), 0.018, if ((ri & 1) == 1) s_rebar_lt else s_rebar);
        }
        for ([_]f32{ 0.16, @min(0.36, mr * 0.88) }) |do| try triRod(m, p_hi.sub(b.ax.mul(do)).sub(b.az.mul(width * 0.41)), p_hi.sub(b.ax.mul(do)).add(b.az.mul(width * 0.41)), 0.014, s_rebar);
    }
}

fn addSculpturalRubble(m: *CadMesh, base_pos: Vec3, out_n: Vec3, tang: Vec3, max_out: f32, count: usize, chunky: bool, seed: f32) !void {
    for (0..count) |ci| {
        const fi: f32 = @floatFromInt(ci);
        const ha = hash1(fi * 3.1 + seed * 7.3, seed, 521);
        const hb = hash1(fi * 5.7 + seed * 11.9, seed * 2.1, 617);
        const hc = hash1(fi * 8.3 + seed * 3.7, ha, 733);
        const hy = (if (chunky) @as(f32, 0.14) else 0.10) + (if (chunky) @as(f32, 0.18) else 0.14) * hb;
        const hz = if (chunky) std.math.clamp(0.20 + 0.22 * hc, 0.18, @max(max_out * 0.90, 0.22)) else std.math.clamp(0.09 + 0.08 * hc, 0.08, @max(max_out * 0.85, 0.09));
        const ax = tang.mul(@cos((hc - 0.5) * 0.62)).add(y_up.mul(@sin((hc - 0.5) * 0.62))).norm();
        const az = ax.cross(y_up).norm();
        const su = if ((ci & 1) == 0) s_rubble else s_rubble_lt;
        try ops.addOrientedBox(m, base_pos.add(tang.mul((ha - 0.5) * (if (chunky) @as(f32, 1.45) else 1.05))).add(out_n.mul((hb - 0.5) * @max(max_out - hz, 0.02))).add(y_up.mul(hy * 0.62)), ax, az.cross(ax).norm(), az, v3((if (chunky) @as(f32, 0.28) else 0.18) + (if (chunky) @as(f32, 0.30) else 0.22) * ha, hy, hz), su, su, false);
    }
}

fn hashU32(p: Vec2, seed: u32) u32 {
    var h: u32 = @bitCast(@as(i32, @intFromFloat(@round(p.x * 4.0))) *% 374761393 +% @as(i32, @intFromFloat(@round(p.y * 4.0))) *% 668265263);
    h ^= seed *% 2246822519;
    h = (h ^ (h >> 13)) *% 1274126177;
    return h ^ (h >> 16);
}
fn isSpanInside(a: Vec2, b: Vec2, max_w: f32) bool {
    for ([3]f32{ 0.25, 0.50, 0.75 }) |t| if (T.wall(a.lerp(b, t)) > max_w) return false;
    return true;
}
fn pointInPoly(p: Vec2, pts: []const Vec2) bool {
    var in = false;
    for (0..pts.len) |i| {
        const a = pts[i];
        const b = pts[(i + pts.len - 1) % pts.len];
        if ((a.y > p.y) != (b.y > p.y) and p.x < a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y)) in = !in;
    }
    return in;
}
fn findInteriorAnchor(pts: []const Vec2, cen: Vec2) ?Vec2 {
    if (pts.len < 3) return null;
    if (T.wall(cen) < -0.95 and pointInPoly(cen, pts)) return cen;
    var bp: ?Vec2 = null;
    var bw: f32 = -0.55;
    var idx: usize = 0;
    while (idx < pts.len) : (idx += @max(@as(usize, 1), pts.len / 12)) {
        const p = pts[idx];
        for ([3]Vec2{ p.lerp(cen, 0.35), p.lerp(pts[(idx + pts.len / 2) % pts.len], 0.50), p.lerp(pts[(idx + pts.len / 3) % pts.len], 0.50) }) |q| {
            const w = T.wall(q);
            if (w < bw and pointInPoly(q, pts)) {
                bw = w;
                bp = q;
            }
        }
    }
    return bp;
}
fn findThickestInterior(loop: contour.Loop) ?struct { pos: Vec2, r_thick: f32 } {
    if (loop.area < 52.0 or loop.pts.len < 3) return null;
    const x0 = loop.min_p.x + 2.0;
    const x1 = loop.max_p.x - 2.0;
    const y0 = loop.min_p.y + 2.0;
    const y1 = loop.max_p.y - 2.0;
    if (x1 < x0 or y1 < y0) return null;
    var bp: ?Vec2 = null;
    var br: f32 = 2.90;
    var py = y0;
    while (py <= y1) : (py += 1.0) {
        var px = x0;
        outer: while (px <= x1) : (px += 1.0) {
            const p = Vec2.init(px, py);
            if (!pointInPoly(p, loop.pts)) continue;
            const rt = -T.wall(p);
            if (rt < br or p.dist(dragon_pit) <= 13.5 or p.dist(baron_pit) <= 13.5) continue;
            for ([4]Vec2{ .{ .x = 2, .y = 0 }, .{ .x = -2, .y = 0 }, .{ .x = 0, .y = 2 }, .{ .x = 0, .y = -2 } }) |d| if (T.wall(p.add(d)) >= -0.5) continue :outer;
            br = rt;
            bp = p;
        }
    }
    return if (bp) |p| .{ .pos = p, .r_thick = br } else null;
}
fn classifyAeroMount(loop: contour.Loop, is_pit: bool, cfg: params.MapArch) ?AeroMount {
    if (is_pit or loop.area < 52.0) return null;
    const tk = findThickestInterior(loop) orelse return null;
    const red = (tk.pos.x + tk.pos.y) > T.size;
    const sym = if (red) Vec2.init(T.size - tk.pos.x, T.size - tk.pos.y) else tk.pos;
    if (tk.r_thick >= 3.68 and loop.area >= 76.0) {
        const hx: u32 = @intFromFloat(@max(0.0, @floor(sym.x * 0.13 + sym.y * 0.19)));
        const hy: u32 = @intFromFloat(@max(0.0, @floor(sym.x * 0.09)));
        return .{ .pos = tk.pos, .sym = sym, .r_thick = tk.r_thick, .clear_r = 4.2, .is_red = red, .kind = switch ((hx +% hy +% cfg.seed) % 4) {
            0 => .lander_rocket,
            2 => .launch_rocket,
            else => .satellite,
        } };
    }
    if (tk.r_thick >= 2.95 and tk.r_thick < 3.68 and loop.area >= 56.0) return .{ .pos = tk.pos, .sym = sym, .r_thick = tk.r_thick, .clear_r = 3.4, .is_red = red, .kind = .rooftop_solar };
    return null;
}
fn addAeroMount(m: *CadMesh, mount: AeroMount, y_deck: f32, cfg: params.MapArch) !void {
    const fy = T.floor(mount.pos);
    const yb = @min(y_deck, fy) - 0.35;
    const xz = chunker.simToXZ(mount.pos);
    const vp = m.verts.items.len;
    const is_sol = mount.kind == .rooftop_solar;
    const ym = fy + if (is_sol) std.math.clamp(cfg.ruin_wall_h_min * 0.86, 1.25, 1.72) else std.math.clamp(cfg.ruin_wall_h_min * 0.92, 1.35, 1.85);
    if (is_sol) {
        const rp = std.math.clamp(mount.r_thick * 0.88, 2.35, 3.35);
        try ops.addCylinder(m, xz, yb, ym + 0.04, rp, rp - 0.16, 8, 0.05, s_wall_outer, s_deck_top);
        m.applyGroundAO(vp, y_deck, 0.42, 0.70);
        return aerospace.addRooftopSolarArray(m, mount.pos, ym, mount.r_thick, mount.is_red, cfg.seed);
    }
    const is_sat = mount.kind == .satellite;
    const rl = if (is_sat) std.math.clamp(mount.r_thick - 0.62, 3.25, 3.72) else std.math.clamp(mount.r_thick - 0.55, 3.40, 3.85);
    const rt: f32 = if (is_sat) 3.26 else 3.45;
    try ops.addCyls(m, xz, &.{ ops.cy(0, 0, yb, ym - 0.32, rl, rl - 0.18, 8, 0.06, s_wall_dark, s_wall_cap), ops.cy(0, 0, ym - 0.42, ym + 0.04, rt, rt - (if (is_sat) @as(f32, 0.08) else 0.07), 8, 0.05, s_wall_outer, s_deck_top) });
    m.applyGroundAO(vp, y_deck, 0.45, 0.68);
    if (is_sat) return aerospace.addDeepSpaceSatellite(m, mount.pos, ym, -2.35 + (hash1(mount.sym.x * 0.21, mount.sym.y * 0.13, cfg.seed) - 0.5) * 0.95, mount.is_red);
    return aerospace.addLunarRocket(m, mount.pos, ym, @as(f32, if (mount.is_red) std.math.pi else 0.0) + (hash1(mount.sym.x * 0.11, mount.sym.y * 0.17, cfg.seed) - 0.5) * 1.40, mount.kind == .lander_rocket, mount.is_red);
}
fn blocksMount(mount_opt: ?AeroMount, a: Vec2, b_opt: ?Vec2, pad_delta: f32) bool {
    const mount = mount_opt orelse return false;
    return (if (b_opt) |b| mount.pos.segDist(a, b) else a.dist(mount.pos)) < (mount.clear_r + pad_delta);
}
