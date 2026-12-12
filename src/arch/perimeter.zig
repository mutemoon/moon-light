const std = @import("std");
const math = @import("math");
const T = @import("../sim/terrain.zig");
const map = @import("../sim/map.zig");
const params = @import("params.zig");
const mesh_mod = @import("mesh.zig");
const ops = @import("ops.zig");
const contour = @import("contour.zig");
const aerospace = @import("aerospace.zig");

const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;
const v3 = ops.v3;
const sim3 = ops.simP3;
const sf = mesh_mod.sf;
const sfE = ops.sfE;

const s_base_wall = sf(.clay, .concrete_panel, 3.2, 0.96);
const s_base_curb: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 4.6, .v_sub = .{ 0.22, 0.78 }, .ao = 0.99, .edge = 0.62 };
const s_wall_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 7.5, .v_sub = .{ 0.22, 0.78 }, .ao = 0.99, .edge = 0.56 };
const s_base_plinth = sf(.stone, .concrete_panel, 3.2, 0.90);
const s_ind_wall = sf(.clay, .ruin_concrete, 2.6, 0.93);
const s_ind_dark = sf(.stone, .ruin_concrete, 2.4, 0.87);
const s_ind_cap: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 4.5, .v_sub = .{ 0.22, 0.78 }, .ao = 0.96, .edge = 0.62 };
const s_ind_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 6.5, .v_sub = .{ 0.22, 0.78 }, .ao = 0.96, .edge = 0.58 };
const s_flute = sf(.wood, .fluted_steel, 1.4, 0.88);
const s_tech = sf(.lacquer, .tech_panel, 1.4, 0.80);
const s_steel = sf(.hemp, .structural_steel, 1.3, 0.91);
const s_rebar_dk = sfE(.soot, .structural_steel, 0.8, 0.84, 0.60);
const s_rebar_lt = sfE(.hemp, .structural_steel, 0.8, 0.84, 0.62);
const s_pipe_hero: Surf = .{ .mat = .clay, .band = .industrial_pipe, .u_scale = 1.6, .ao = 0.98, .rough_override = 0.46, .metal_override = 0.28, .edge = 0.68 };
const s_pipe_sec: Surf = .{ .mat = .hemp, .band = .industrial_pipe, .u_scale = 1.5, .ao = 0.94, .rough_override = 0.42, .metal_override = 0.40, .edge = 0.62 };
const s_flange_lt: Surf = .{ .mat = .clay, .band = .structural_steel, .u_scale = 1.2, .ao = 0.98, .rough_override = 0.42, .metal_override = 0.34, .edge = 0.72 };
const s_pipe_dk = sf(.wood, .industrial_pipe, 1.5, 0.86);
const s_cable: Surf = .{ .mat = .soot, .band = null, .ao = 0.82, .rough_override = 0.40, .metal_override = 0.28 };
const s_blue_slot = sf(.lumen, null, 1.0, 1.00);
const s_red_slot = sf(.ms_crimson, null, 1.0, 1.00);

const overpass_nw = Vec2{ .x = 13.5, .y = 134.5 };
const overpass_se = Vec2{ .x = 134.5, .y = 13.5 };
const bastion_spots = [4]Vec2{ .{ .x = -4.5, .y = 47.0 }, .{ .x = 47.0, .y = -4.5 }, .{ .x = 101.0, .y = 152.5 }, .{ .x = 152.5, .y = 101.0 } };
const cupola_spots = [3]Vec2{ .{ .x = 120.5, .y = 145.2 }, .{ .x = 129.6, .y = 145.4 }, .{ .x = 145.2, .y = 124.5 } };

const WallSide = enum { south, north, west, east };
const BreachKind = enum { pipe_trench, west_culvert, jagged_rebar, east_slab_collapse, parapet_v, clean_break };
const BreachDef = struct { BreachKind, WallSide, f32, f32, f32, f32, u32 };
const breach_defs = [10]BreachDef{
    .{ .pipe_trench, .south, 84.0, 10.2, 7.2, 0.50, 103 },
    .{ .pipe_trench, .north, 64.0, 10.2, 7.2, 0.52, 211 },
    .{ .west_culvert, .west, 75.0, 8.6, 5.7, 0.56, 307 },
    .{ .jagged_rebar, .west, 105.0, 4.8, 2.9, 0.30, 409 },
    .{ .east_slab_collapse, .east, 46.0, 6.8, 4.5, 0.56, 521 },
    .{ .east_slab_collapse, .east, 78.0, 6.8, 4.5, 0.58, 631 },
    .{ .parapet_v, .south, 106.5, 3.8, 2.2, 0.48, 743 },
    .{ .parapet_v, .north, 41.5, 3.8, 2.2, 0.52, 857 },
    .{ .clean_break, .south, 66.5, 4.2, 2.7, 0.25, 919 },
    .{ .clean_break, .north, 81.5, 4.2, 2.7, 0.25, 977 },
};
const core_fracs = [6]f32{ 0.85, 0.90, 0.0, 0.78, 0.0, 0.92 };
const side_outs = [4]Vec2{ .{ .x = 0, .y = -1 }, .{ .x = 0, .y = 1 }, .{ .x = -1, .y = 0 }, .{ .x = 1, .y = 0 } };
const side_norm_c = [4]f32{ 5.6, 142.4, 5.6, 143.2 };

fn nomPos(sd: WallSide, c: f32) Vec2 {
    const nc = side_norm_c[@backingInt(sd)];
    return if (sd == .south or sd == .north) .{ .x = c, .y = nc } else .{ .x = nc, .y = c };
}

const SideProfile = struct { edge: [149]f32, base_c: f32, lane_c: f32, corn_c: f32, step_base: f32, step_corn: f32 };
const SegInfo = struct { active: bool = false, zone_a: bool = false, is_red: bool = false, near_bastion: bool = false, near_overpass: bool = false, breach_id: ?u8 = null, seg_len: f32 = 0.0, bay_id: u32 = 0, h: f32 = 2.45, plinth_h: f32 = 0.65, mid: Vec2 = .{}, mid_c: Vec2 = .{}, n_out: Vec2 = .{ .x = 0, .y = 1 }, yaw: f32 = 0.0 };
const BreachSnap = struct { sum_c: Vec2 = .{}, sum_out: Vec2 = .{}, sum_tan: Vec2 = .{}, count: f32 = 0.0, sh_a: Vec2 = .{}, sh_a_dist: f32 = 1e9, sh_b: Vec2 = .{}, sh_b_dist: f32 = 1e9, mid_c: Vec2 = .{}, mid_dist: f32 = 1e9 };
const BreachFrame = struct {
    center: Vec2,
    tan: Vec2,
    out: Vec2,
    yaw: f32,
    half_gap: f32,
    floor_c: f32,
    floor_a: f32,
    floor_b: f32,
    wall_h: f32,
    wall_thick: f32,
    sill_h: f32,
    fn simAt(bf: BreachFrame, s: f32, d: f32) Vec2 {
        return .{ .x = bf.center.x + bf.tan.x * s + bf.out.x * d, .y = bf.center.y + bf.tan.y * s + bf.out.y * d };
    }
    fn worldAt(bf: BreachFrame, s: f32, d: f32, y: f32) Vec3 {
        return sim3(bf.simAt(s, d), y);
    }
    fn floorAt(bf: BreachFrame, s: f32, d: f32) f32 {
        return T.floor(bf.simAt(s, d));
    }
};

fn addRebar(m: *CadMesh, origin: Vec3, out_dir: Vec3, span_dir: Vec3, reach: f32, height: f32, seed: u32) !void {
    try ops.addWeldedRebarGrid(m, .{ .origin = origin, .out_dir = out_dir, .span_dir = span_dir, .reach = reach, .height = height, .seed = seed, .surf_a = s_rebar_dk, .surf_b = s_rebar_lt });
}

fn emitBaseShell(m: *CadMesh, ai: Vec2, bi: Vec2, ao: Vec2, bo: Vec2, apl: Vec2, bpl: Vec2, aic: Vec2, bic: Vec2, fa: f32, fb: f32, fma: f32, fmb: f32, pl_h: f32, ua: f32, ub: f32, c: struct { f32, Surf, f32, Surf, f32, f32, f32, Surf, f32, f32, Surf }) !void {
    const pta = fa + pl_h;
    const ptb = fb + pl_h;
    try ops.addQuadsUV(m, &.{
        .{ bpl, fmb - c[0], apl, fma - c[0], apl, pta, bpl, ptb, ua, ub, c[1] },
        .{ ao, pta + c[2], bo, ptb + c[2], bpl, ptb, apl, pta, ua, ub, c[3] },
        .{ aic, fa - c[4], bic, fb - c[4], bic, fb + c[5], aic, fa + c[5], ua, ub, c[1] },
        .{ aic, fa + c[5], bic, fb + c[5], bi, fb + c[5] + c[6], ai, fa + c[5] + c[6], ua, ub, c[7] },
        .{ ai, fa + c[5] - c[8], bi, fb + c[5] - c[8], bi, fb + c[9], ai, fa + c[9], ua, ub, c[10] },
        .{ bo, ptb - c[8], ao, pta - c[8], ao, fa + c[9], bo, fb + c[9], ua, ub, c[10] },
    });
}

fn emitCopingEnds(m: *CadMesh, p_trig: bool, n_trig: bool, oa: Vec2, ob: Vec2, ia: Vec2, ib: Vec2, fa: f32, fb: f32, ylo: f32, yhi: f32, s: Surf) !void {
    if (p_trig) try ops.addSimQuad(m, oa, fa + ylo, ia, fa + ylo, ia, fa + yhi, oa, fa + yhi, s);
    if (n_trig) try ops.addSimQuad(m, ib, fb + ylo, ob, fb + ylo, ob, fb + yhi, ib, fb + yhi, s);
}

pub fn buildPerimeterRing(gpa: std.mem.Allocator, m: *CadMesh, loop: contour.Loop, cfg: params.MapArch) !void {
    if (loop.pts.len < 8) return;
    var profs: [4]SideProfile = undefined;
    for ([4]WallSide{ .south, .north, .west, .east }, 0..) |sd, i| profs[i] = scanSideProfile(sd);
    const raw = [_]Vec2{
        .{ .x = 6.2, .y = 6.2 },                            .{ .x = profs[2].base_c, .y = 11.5 },               .{ .x = profs[2].base_c, .y = profs[2].step_base }, .{ .x = profs[2].lane_c, .y = profs[2].step_base },
        .{ .x = profs[2].lane_c, .y = profs[2].step_corn }, .{ .x = profs[2].corn_c, .y = profs[2].step_corn }, .{ .x = profs[2].corn_c, .y = 127.0 },              .{ .x = 21.0, .y = profs[1].corn_c },
        .{ .x = profs[1].step_corn, .y = profs[1].corn_c }, .{ .x = profs[1].step_corn, .y = profs[1].lane_c }, .{ .x = profs[1].step_base, .y = profs[1].lane_c }, .{ .x = profs[1].step_base, .y = profs[1].base_c },
        .{ .x = 136.5, .y = profs[1].base_c },              .{ .x = 141.8, .y = 141.8 },                        .{ .x = profs[3].base_c, .y = 136.5 },              .{ .x = profs[3].base_c, .y = profs[3].step_base },
        .{ .x = profs[3].lane_c, .y = profs[3].step_base }, .{ .x = profs[3].lane_c, .y = profs[3].step_corn }, .{ .x = profs[3].corn_c, .y = profs[3].step_corn }, .{ .x = profs[3].corn_c, .y = 21.0 },
        .{ .x = 127.0, .y = profs[0].corn_c },              .{ .x = profs[0].step_corn, .y = profs[0].corn_c }, .{ .x = profs[0].step_corn, .y = profs[0].lane_c }, .{ .x = profs[0].step_base, .y = profs[0].lane_c },
        .{ .x = profs[0].step_base, .y = profs[0].base_c }, .{ .x = 11.5, .y = profs[0].base_c },
    };
    var sub_pts: std.ArrayList(Vec2) = .empty;
    defer sub_pts.deinit(gpa);
    for (0..raw.len) |idx| {
        const pa = raw[idx];
        const pb = raw[(idx + 1) % raw.len];
        const pcs: usize = if (pa.dist(pb) <= 3.6) 1 else @max(1, @as(usize, @intFromFloat(@ceil(pa.dist(pb) / 2.10))));
        for (0..pcs) |k| try sub_pts.append(gpa, pa.lerp(pb, @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(pcs))));
    }
    const pts = sub_pts.items;
    const n = pts.len;
    if (n < 8) return;
    const wt = cfg.outer_wall_thick;
    var loops: [8][]Vec2 = undefined;
    var alloc_n: usize = 0;
    errdefer for (0..alloc_n) |li| gpa.free(loops[li]);
    for ([8]f32{ wt, wt + 0.36, wt + 0.42, -0.04, 0.0, wt + 0.16, 0.12, wt - 0.12 }, 0..) |d, li| {
        loops[li] = try contour.offsetLoop(gpa, pts, d);
        alloc_n += 1;
    }
    defer for (loops) |lp| gpa.free(lp);
    const flts = try gpa.alloc(f32, n * 2);
    defer gpa.free(flts);
    const floor_in = flts[0..n];
    const floor_min = flts[n .. 2 * n];
    for (0..n) |k| {
        floor_in[k] = T.floor(pts[k]);
        floor_min[k] = @min(floor_in[k], @min(T.floor(loops[0][k]), T.floor(loops[2][k])));
    }
    const segs = try gpa.alloc(SegInfo, n);
    defer gpa.free(segs);
    var snaps: [breach_defs.len]BreachSnap = @splat(.{});
    classifyPerimeterSegs(pts, loops[0], segs, &snaps, cfg);
    try emitPerimeterSegs(m, pts, loops, floor_in, floor_min, segs, cfg);
    try emitBaseFortressPiers(m, profs, cfg);
    for ([4]WallSide{ .south, .north, .west, .east }, profs) |sd, p| try emitSciFiBumpModules(m, sd, p, cfg);
    for (breach_defs, 0..) |bd, bi| {
        const bf = resolveBreachFrame(bd, snaps[bi], cfg);
        const seed = cfg.seed +% bd[6];
        switch (bd[0]) {
            .pipe_trench => try buildMassivePipeTrenchBreach(m, bf, seed, bi == 1),
            .west_culvert => try buildWestCurvedCulvertBreach(m, bf, seed),
            .east_slab_collapse => try buildEastSlabCollapseBreach(m, bf, seed, bi == 5),
            .clean_break, .jagged_rebar, .parapet_v => try buildStdBreach(m, bf, seed, bd[0], bi == 7),
        }
    }
}

fn classifyPerimeterSegs(pts: []const Vec2, outer_wall: []const Vec2, segs: []SegInfo, snaps: *[breach_defs.len]BreachSnap, cfg: params.MapArch) void {
    const fnts = [2]struct { Vec2, f32 }{ .{ map.fountain.mul(1.0 / map.unit_per_m), cfg.blue_cloister_r + 0.55 }, .{ map.turned(map.fountain).mul(1.0 / map.unit_per_m), cfg.red_citadel_r + 2.50 } };
    var arc_acc: f32 = 0.0;
    for (0..pts.len) |idx| {
        const ni = (idx + 1) % pts.len;
        const a_in = pts[idx];
        const b_in = pts[ni];
        const slen = a_in.dist(b_in);
        const mid = a_in.lerp(b_in, 0.5);
        const mid_c = Vec2{ .x = (a_in.x + b_in.x + outer_wall[idx].x + outer_wall[ni].x) * 0.25, .y = (a_in.y + b_in.y + outer_wall[idx].y + outer_wall[ni].y) * 0.25 };
        const n_out = contour.leftNormal(a_in, b_in);
        const tan = if (slen > 1e-4) b_in.sub(a_in).mul(1.0 / slen) else Vec2.init(1, 0);
        const zone_a = T.built(mid.sub(n_out.mul(2.5))) > 0.35;
        const d_ov = @min(mid.dist(overpass_nw), mid.dist(overpass_se));
        const in_ov = cfg.overpass_enable and (d_ov < 5.65 or @min(a_in.dist(overpass_nw), a_in.dist(overpass_se)) < 5.20 or @min(b_in.dist(overpass_nw), b_in.dist(overpass_se)) < 5.20);
        const near_ov = cfg.overpass_enable and d_ov < 12.6;
        const near_bast = blk: {
            for (bastion_spots) |bp| if (mid.dist(bp) < 5.5) break :blk true;
            for (cupola_spots) |cp| if (mid.dist(cp) < 4.2) break :blk true;
            break :blk false;
        };
        const bay_id: u32 = @intFromFloat(@floor(arc_acc / (if (zone_a) @as(f32, 6.4) else 6.2)));
        var bid: ?u8 = null;
        var in_core = false;
        if (!zone_a) for (breach_defs, 0..) |bd, bi| {
            if (!onWallSide(mid, bd[1])) continue;
            const rel = sideCoord(mid, bd[1]) - bd[2];
            const ra = @abs(rel);
            if (ra > bd[3]) continue;
            bid = @intCast(bi);
            in_core = ra < bd[4] * core_fracs[@backingInt(bd[0])];
            var sn = &snaps[bi];
            sn.sum_c = sn.sum_c.add(mid_c);
            sn.sum_out = sn.sum_out.add(n_out);
            sn.sum_tan = sn.sum_tan.add(tan);
            sn.count += 1.0;
            if (ra < sn.mid_dist) {
                sn.mid_dist = ra;
                sn.mid_c = mid_c;
            }
            const sht = bd[4] + 0.75;
            if (@abs(rel + sht) < sn.sh_a_dist) {
                sn.sh_a_dist = @abs(rel + sht);
                sn.sh_a = mid_c;
            }
            if (@abs(rel - sht) < sn.sh_b_dist) {
                sn.sh_b_dist = @abs(rel - sht);
                sn.sh_b = mid_c;
            }
            break;
        };
        const h_seg = computeSteppedHeight(mid, zone_a, bid, near_ov, d_ov, bay_id, cfg);
        const in_fnt = for (fnts) |fn_| {
            if (mid.dist(fn_[0]) < fn_[1] or a_in.dist(fn_[0]) < fn_[1] - 0.6 or b_in.dist(fn_[0]) < fn_[1] - 0.6) break true;
        } else false;
        segs[idx] = .{ .active = (slen >= 0.05) and !in_fnt and !in_ov and !in_core, .zone_a = zone_a, .is_red = (mid.x + mid.y) > T.size, .near_bastion = near_bast, .near_overpass = near_ov, .breach_id = bid, .seg_len = slen, .bay_id = bay_id, .h = h_seg, .plinth_h = if (zone_a) 0.65 else if (bid != null) @min(0.68, @max(0.28, h_seg * 0.62)) else 0.70, .mid = mid, .mid_c = mid_c, .n_out = n_out, .yaw = std.math.atan2(b_in.y - a_in.y, b_in.x - a_in.x) };
        arc_acc += slen;
    }
}

fn emitPerimeterSegs(m: *CadMesh, pts: []const Vec2, loops: [8][]Vec2, floor_in: []const f32, floor_min: []const f32, segs: []const SegInfo, cfg: params.MapArch) !void {
    const n = pts.len;
    var u_acc: f32 = 0.0;
    var u_top_acc: f32 = 0.0;
    var ja: f32 = 2.0;
    var pa: f32 = 3.6;
    var jb: f32 = 1.8;
    var bb: f32 = 2.7;
    var ab: f32 = 8.0;
    var cb: f32 = 1.5;
    for (0..n) |idx| {
        const sg = segs[idx];
        if (!sg.active) {
            ja = 2.0;
            pa = 3.6;
            jb = 1.8;
            bb = 2.4;
            continue;
        }
        const psg = segs[(idx + n - 1) % n];
        const ni = (idx + 1) % n;
        const nsg = segs[ni];
        const ai = pts[idx];
        const bi = pts[ni];
        const ao = loops[0][idx];
        const bo = loops[0][ni];
        const fa = floor_in[idx];
        const fb = floor_in[ni];
        const fma = floor_min[idx];
        const fmb = floor_min[ni];
        const du = sg.seg_len / 10.2;
        const ub = u_acc + du;
        const dut = sg.seg_len / 16.0;
        const ubt = u_top_acc + dut;
        if (sg.zone_a) {
            const blo = sg.h - 0.68;
            const bhi = sg.h - 0.28;
            try emitBaseShell(m, ai, bi, ao, bo, loops[1][idx], loops[1][ni], loops[3][idx], loops[3][ni], fa, fb, fma, fmb, sg.plinth_h, u_acc, ub, .{ 1.65, s_base_plinth, 0.04, s_base_curb, 0.55, 0.24, 0.04, s_base_curb, 0.0, blo, s_base_wall });
            const uaf = u_acc * 4.5;
            const ubf = ub * 4.5;
            try ops.addQuadsUV(m, &.{
                .{ ai, fa + blo, bi, fb + blo, loops[6][ni], fb + blo, loops[6][idx], fa + blo, u_acc, ub, s_tech },
                .{ loops[7][idx], fa + blo, loops[7][ni], fb + blo, bo, fb + blo, ao, fa + blo, u_acc, ub, s_tech },
                .{ loops[6][idx], fa + blo, loops[6][ni], fb + blo, loops[6][ni], fb + bhi, loops[6][idx], fa + bhi, uaf, ubf, s_flute },
                .{ loops[7][ni], fb + blo, loops[7][idx], fa + blo, loops[7][idx], fa + bhi, loops[7][ni], fb + bhi, uaf, ubf, s_flute },
                .{ loops[6][idx], fa + bhi, loops[6][ni], fb + bhi, loops[4][ni], fb + bhi, loops[4][idx], fa + bhi, u_acc, ub, s_base_plinth },
                .{ loops[5][idx], fa + bhi, loops[5][ni], fb + bhi, loops[7][ni], fb + bhi, loops[7][idx], fa + bhi, u_acc, ub, s_base_plinth },
                .{ loops[4][idx], fa + bhi, loops[4][ni], fb + bhi, loops[4][ni], fb + sg.h, loops[4][idx], fa + sg.h, u_acc, ub, s_base_curb },
                .{ loops[5][ni], fb + bhi, loops[5][idx], fa + bhi, loops[5][idx], fa + sg.h, loops[5][ni], fb + sg.h, u_acc, ub, s_base_curb },
                .{ loops[4][idx], fa + sg.h, loops[4][ni], fb + sg.h, loops[5][ni], fb + sg.h, loops[5][idx], fa + sg.h, u_top_acc, ubt, s_wall_top },
            });
            try emitSegmentBulkheads(m, ai, bi, ao, bo, loops[1][idx], loops[1][ni], fa, fb, fma - 1.65, fmb - 1.65, sg, psg, nsg, s_base_curb, s_base_plinth);
            try emitCopingEnds(m, !psg.active or !psg.zone_a or @abs(sg.h - psg.h) > 0.04, !nsg.active or !nsg.zone_a or @abs(sg.h - nsg.h) > 0.04, loops[5][idx], loops[5][ni], loops[4][idx], loops[4][ni], fa, fb, bhi, sg.h, s_base_curb);
            ja = try emitStepRun(ja, sg.seg_len, 4.6, m, ai, bi, ao, bo, fa, fb, fma, fmb, sg, blo, cfg.seed, .joint);
            pa = try emitStepRun(pa, sg.seg_len, 8.4, m, ai, bi, ao, bo, fa, fb, fma, fmb, sg, 0, cfg.seed, .pilaster);
        } else {
            const is_br = sg.breach_id != null;
            const top_s = if (is_br) s_ind_dark else s_ind_cap;
            const cope: f32 = if (!is_br and sg.h > 1.75) 0.22 else 0.0;
            const sh_h = sg.h - cope;
            try emitBaseShell(m, ai, bi, ao, bo, loops[2][idx], loops[2][ni], loops[3][idx], loops[3][ni], fa, fb, fma, fmb, sg.plinth_h, u_acc, ub, .{ 1.75, s_ind_dark, 0.05, s_ind_dark, 0.65, if (is_br) @min(0.20, sg.h * 0.35) else 0.24, 0.03, s_ind_cap, 0.02, sh_h, if (is_br) s_ind_dark else s_ind_wall });
            if (cope > 0.01) {
                const kia = ai.lerp(loops[4][idx], 0.56);
                const kib = bi.lerp(loops[4][ni], 0.56);
                const koa = ao.lerp(loops[5][idx], 0.62);
                const kob = bo.lerp(loops[5][ni], 0.62);
                try ops.addQuadsUV(m, &.{
                    .{ ai, fa + sh_h, bi, fb + sh_h, kib, fb + sh_h, kia, fa + sh_h, u_acc, ub, s_ind_dark },
                    .{ koa, fa + sh_h, kob, fb + sh_h, bo, fb + sh_h, ao, fa + sh_h, u_acc, ub, s_ind_dark },
                    .{ kia, fa + sh_h, kib, fb + sh_h, kib, fb + sg.h, kia, fa + sg.h, u_acc, ub, s_ind_cap },
                    .{ kob, fb + sh_h, koa, fa + sh_h, koa, fa + sg.h, kob, fb + sg.h, u_acc, ub, s_ind_cap },
                    .{ kia, fa + sg.h, kib, fb + sg.h, kob, fb + sg.h, koa, fa + sg.h, u_top_acc, ubt, s_ind_top },
                });
                try emitCopingEnds(m, !psg.active or psg.zone_a or psg.breach_id != null or @abs(sg.h - psg.h) > 0.04, !nsg.active or nsg.zone_a or nsg.breach_id != null or @abs(sg.h - nsg.h) > 0.04, koa, kob, kia, kib, fa, fb, sh_h, sg.h, s_ind_cap);
            } else {
                try m.addQuadUV(sim3(ai, fa + sg.h), sim3(bi, fb + sg.h), sim3(bo, fb + sg.h), sim3(ao, fa + sg.h), u_top_acc, ubt, top_s);
            }
            try emitSegmentBulkheads(m, ai, bi, ao, bo, loops[2][idx], loops[2][ni], fa, fb, fma - 1.75, fmb - 1.75, sg, psg, nsg, top_s, s_ind_dark);
            if (!is_br and !sg.near_overpass) {
                jb = try emitStepRun(jb, sg.seg_len, 4.4, m, ai, bi, ao, bo, fa, fb, fma, fmb, sg, sh_h, cfg.seed, .joint_b);
                if (!sg.near_bastion) bb = try emitStepRun(bb, sg.seg_len, 5.4, m, ai, bi, ao, bo, fa, fb, fma, fmb, sg, 0, cfg.seed, .counterfort);
                ab = try emitStepRun(ab, sg.seg_len, 19.0, m, ai, bi, ao, bo, fa, fb, fma, fmb, sg, 0, cfg.seed, .alcove);
                if (ops.hash1(@as(f32, @floatFromInt(sg.bay_id / 2)) * 3.3, 4.1, cfg.seed + 137) > 0.44 and sg.h > 1.85) {
                    const pac = ai.add(sg.n_out.mul(-0.14));
                    const pbc = bi.add(sg.n_out.mul(-0.14));
                    try ops.addRod(m, sim3(pac, fa + 0.62), sim3(pbc, fb + 0.62), 0.072, 4, true, s_pipe_sec);
                    try ops.bm(m, sim3(pac, fa + 0.94), sim3(pbc, fb + 0.94), 0.11, 0.08, s_tech);
                    cb = try emitStepRun(cb, sg.seg_len, 3.8, m, ai, bi, ao, bo, fa, fb, fma, fmb, sg, 0, cfg.seed, .clamp);
                }
            } else {
                bb = 2.0;
                jb = 1.6;
            }
        }
        u_acc = ub;
        u_top_acc = ubt;
    }
}

const StepKind = enum { joint, joint_b, pilaster, counterfort, alcove, clamp };
fn emitStepRun(acc_in: f32, seg_len: f32, step: f32, m: *CadMesh, a_in: Vec2, b_in: Vec2, a_out: Vec2, b_out: Vec2, fa: f32, fb: f32, fma: f32, fmb: f32, sg: SegInfo, top_h: f32, seed: u32, kind: StepKind) !f32 {
    var pos = step - acc_in;
    while (pos <= seg_len) : (pos += step) {
        const fr = pos / seg_len;
        const fy = fa + (fb - fa) * fr;
        const pi = a_in.lerp(b_in, fr);
        const po = a_out.lerp(b_out, fr);
        switch (kind) {
            .joint, .joint_b => {
                const yib = fy + (if (kind == .joint) @as(f32, 0.22) else 0.24);
                const yt = fy + top_h - 0.02;
                const yob = fy + sg.plinth_h + 0.02;
                if (yt > yib + 0.25) {
                    try ops.xformBox(m, pi, 0.0, sg.yaw, ops.b5(0, yib + (yt - yib) * 0.5, 0.004, 0.0225, (yt - yib) * 0.5, 0.011, s_tech, s_tech));
                    if (yt > yob + 0.25) try ops.xformBox(m, po, 0.0, sg.yaw, ops.b5(0, yob + (yt - yob) * 0.5, -0.004, 0.0225, (yt - yob) * 0.5, 0.011, s_tech, s_tech));
                }
            },
            .pilaster => {
                const ph = sg.h - 0.28;
                try ops.xformBoxes(m, pi, fy, sg.yaw, &.{ ops.bc(0, ph * 0.5 - 0.15, 0.11, 0.30, ph * 0.5 + 0.15, 0.15, 0.035, s_base_curb, null), ops.b5(0, ph * 0.58, 0.255, 0.065, 0.34, 0.025, s_tech, null), ops.b5(0, ph * 0.58, 0.276, 0.026, 0.26, 0.012, if (sg.is_red) s_red_slot else s_blue_slot, null), ops.b5(0, ph + 0.02, 0.12, 0.32, 0.045, 0.16, s_steel, null) });
            },
            .counterfort => {
                const bh = sg.h * @min(0.92, 0.88 + 0.12 * ops.hash1(po.x * 0.19, po.y * 0.19, seed +% sg.bay_id *% 17));
                const vs = m.verts.items.len;
                const fb0 = ((fma + (fmb - fma) * fr) - fy) - 1.45;
                try ops.addTrapezoidButtress(m, 0.42, fb0, bh, 0.12, -1.15, -0.54, s_ind_wall, s_ind_cap);
                try ops.addTrapezoidButtress(m, 0.50, fb0, 0.78, 0.08, -1.28, -1.04, s_ind_dark, s_ind_dark);
                try ops.addBox5(m, v3(0, bh + 0.045, -0.26), v3(0.45, 0.05, 0.34), s_steel, s_steel);
                try ops.addBeam(m, v3(0, 0.72, -1.12), v3(0, bh * 0.78, -0.62), 0.13, 0.13, v3(1, 0, 0), s_steel);
                ops.xformSim(m, vs, po, fy, sg.yaw);
            },
            .alcove => {
                const ha = ops.hash1(@as(f32, @floatFromInt(sg.bay_id)) * 2.7, sg.mid.y * 0.17, seed + 89);
                if (ha > 0.36 and sg.h >= 1.85) {
                    const inner = ha > 0.64 or sg.near_bastion;
                    const zs: f32 = if (inner) 1.0 else -1.0;
                    const yb: f32 = if (inner) 0.34 else 0.74;
                    const ah = @min(1.16, @max(0.62, sg.h - yb - 0.36));
                    const ay = yb + ah * 0.5;
                    const vs = m.verts.items.len;
                    try ops.addBoxes(m, &.{ ops.b5(0, ay, zs * 0.06, 0.76, ah * 0.5 + 0.09, 0.09, s_ind_dark, s_ind_cap), ops.b5(0, ay, zs * 0.12, 0.60, ah * 0.44, 0.06, s_tech, null), ops.b5(0.40, ay - 0.06, zs * 0.17, 0.14, 0.22, 0.06, s_steel, null) });
                    for (0..3) |li| try ops.addBox5(m, v3(-0.10, ay - 0.24 + @as(f32, @floatFromInt(li)) * 0.24, zs * 0.165), v3(0.34, 0.032, 0.032), s_steel, s_steel);
                    ops.xformSim(m, vs, if (inner) pi else po, fy, sg.yaw);
                }
            },
            .clamp => try ops.xformBox(m, pi, fy, sg.yaw, ops.b5(0, 0.78, 0.11, 0.06, 0.24, 0.11, s_steel, s_steel)),
        }
    }
    return @mod(acc_in + seg_len, step);
}

fn scanStep(edge: *const [149]f32, lo: usize, hi: usize, thresh: f32, is_low: bool, fallback: f32) f32 {
    if (is_low) {
        for (lo..hi + 1) |si| if (edge[si] >= thresh) return @as(f32, @floatFromInt(si)) - 0.5;
    } else {
        var si = hi;
        while (si >= lo) : (si -= 1) {
            if (edge[si] <= thresh) return @as(f32, @floatFromInt(si)) + 0.5;
            if (si == lo) break;
        }
    }
    return fallback;
}

fn scanSideProfile(side: WallSide) SideProfile {
    const is_low = (side == .south or side == .west);
    const dir_s: f32 = if (is_low) 0.25 else -0.25;
    const start_c: f32 = if (is_low) 0.5 else T.size - 0.5;
    var edge: [149]f32 = @splat(0.0);
    for (0..149) |si| {
        const s: f32 = @floatFromInt(si);
        var c = start_c;
        edge[si] = blk: {
            for (0..142) |_| {
                if (T.wall(if (side == .south or side == .north) Vec2{ .x = s, .y = c } else Vec2{ .x = c, .y = s }) > 0.0) break :blk c;
                c += dir_s;
            }
            break :blk if (is_low) 12.0 else T.size - 12.0;
        };
    }
    const rngs = if (is_low) [3][2]usize{ .{ 16, 45 }, .{ 50, 108 }, .{ 115, 127 } } else [3][2]usize{ .{ 104, 133 }, .{ 40, 99 }, .{ 21, 34 } };
    var ext: [3]f32 = @splat(if (is_low) 20.0 else T.size - 20.0);
    for (rngs, 0..) |r, k| for (r[0]..r[1]) |si| {
        ext[k] = if (is_low) @min(ext[k], edge[si]) else @max(ext[k], edge[si]);
    };
    const bc = if (is_low) std.math.clamp(ext[0] - 0.34, 3.8, 6.2) else std.math.clamp(ext[0] + 0.34, T.size - 6.2, T.size - 3.8);
    const lc = if (is_low) std.math.clamp(ext[1] - 0.30, bc + 1.5, 8.2) else std.math.clamp(ext[1] + 0.30, T.size - 8.2, bc - 1.5);
    const cc = if (is_low) std.math.clamp(ext[2] - 0.30, lc + 1.8, 11.2) else std.math.clamp(ext[2] + 0.30, T.size - 11.2, lc - 1.8);
    return .{ .edge = edge, .base_c = bc, .lane_c = lc, .corn_c = cc, .step_base = if (is_low) scanStep(&edge, 41, 54, bc + 1.45, true, 47.0) else scanStep(&edge, 93, 107, bc - 1.45, false, 101.0), .step_corn = if (is_low) scanStep(&edge, 108, 121, lc + 1.85, true, 115.0) else scanStep(&edge, 26, 40, lc - 1.85, false, 33.0) };
}

fn sideFrame(side: WallSide, s: f32, c: f32) struct { pos: Vec2, yaw: f32, out: Vec2 } {
    const yaws = [4]f32{ std.math.pi, 0.0, std.math.pi * 0.5, -std.math.pi * 0.5 };
    return .{ .pos = if (side == .south or side == .north) .{ .x = s, .y = c } else .{ .x = c, .y = s }, .yaw = yaws[@backingInt(side)], .out = side_outs[@backingInt(side)] };
}

fn emitBaseFortressPiers(m: *CadMesh, profs: [4]SideProfile, cfg: params.MapArch) !void {
    const wt = cfg.outer_wall_thick;
    const base_h = 2.68 * std.math.clamp(cfg.outer_wall_h / 2.45, 0.88, 1.15);
    const order = [4]WallSide{ .south, .west, .north, .east };
    for (order) |sd| {
        const pr = profs[@backingInt(sd)];
        const is_red = sd == .north or sd == .east;
        const spots: [3]f32 = if (is_red) .{ 105.0, 116.0, 128.0 } else .{ 19.5, 31.5, 43.0 };
        for (spots, 0..) |s_pos, pi| {
            const fr = sideFrame(sd, s_pos, pr.base_c);
            const po = fr.pos.add(fr.out.mul(wt));
            if (blk: {
                for (cupola_spots) |cp| if (po.dist(cp) < 4.5) break :blk true;
                break :blk false;
            }) continue;
            const fy = T.floor(fr.pos);
            const br = (@min(fy, T.floor(fr.pos.add(fr.out.mul(wt + 2.8)))) - fy) - 1.55;
            const ph = base_h + (if (pi == 1) @as(f32, 0.42) else 0.30);
            const hw: f32 = if (pi == 1) 1.85 else 1.65;
            const proj: f32 = if (pi == 1) 2.65 else 2.35;
            const nlo = ph - 0.62;
            const nhi = ph - 0.26;
            try ops.xformBoxes(m, fr.pos, fy, fr.yaw, &.{
                ops.bc(0, (br + 0.72) * 0.5, -wt * 0.5 - proj * 0.52, hw + 0.38, (0.72 - br) * 0.5, (wt + proj) * 0.52 + 0.32, 0.06, s_base_plinth, s_base_curb),
                ops.bc(0, (0.65 + nlo) * 0.5, -wt * 0.5 - proj * 0.5, hw, (nlo - 0.65) * 0.5 + 0.05, (wt + proj) * 0.5, 0.04, s_base_wall, null),
                ops.b5(0, (nlo + nhi) * 0.5, -wt * 0.5 - proj * 0.5, hw - 0.14, (nhi - nlo) * 0.5 + 0.02, (wt + proj) * 0.5 - 0.12, s_flute, s_tech),
                ops.bc(0, (nhi + ph) * 0.5, -wt * 0.5 - proj * 0.5, hw + 0.12, (ph - nhi) * 0.5, (wt + proj) * 0.5 + 0.12, 0.05, s_base_curb, s_wall_top),
                ops.b5(0, ph * 0.52, 0.015, 0.11, 0.54, 0.022, s_tech, null),
                ops.b5(0, ph * 0.52, 0.036, 0.036, 0.42, 0.012, if (is_red) s_red_slot else s_blue_slot, null),
            });
        }
    }
    for (order) |sd| {
        const pr = profs[@backingInt(sd)];
        const fr = sideFrame(sd, pr.step_base, (pr.base_c + pr.lane_c) * 0.5);
        const fy = T.floor(fr.pos);
        const h_step = base_h + 0.24;
        try ops.xformBox(m, fr.pos, fy, fr.yaw, ops.bc(0, h_step * 0.5 - 0.55, -wt * 0.50, 1.48, h_step * 0.5 + 0.55, @abs(pr.lane_c - pr.base_c) * 0.5 + wt * 0.68, 0.06, s_base_wall, s_wall_top));
        try aerospace.addSolarPanelUnit(m, sim3(fr.pos.add(fr.out.mul(wt * 0.50)), fy + h_step), aerospace.sun_panel_yaw, 2.25, 1.35, 0.58, 0.48, false);
    }
}

fn wallCoordAt(side: WallSide, prof: SideProfile, s: f32) f32 {
    return if (side == .south or side == .west) (if (s < prof.step_base) prof.base_c else if (s < prof.step_corn) prof.lane_c else prof.corn_c) else (if (s > prof.step_base) prof.base_c else if (s > prof.step_corn) prof.lane_c else prof.corn_c);
}

fn emitSciFiBumpModules(m: *CadMesh, side: WallSide, prof: SideProfile, cfg: params.MapArch) !void {
    const is_low = (side == .south or side == .west);
    const is_red = (side == .north or side == .east);
    var s_idx: usize = 16;
    while (s_idx <= 132) {
        const sf_v: f32 = @floatFromInt(s_idx);
        const wc = wallCoordAt(side, prof, sf_v);
        const dep = if (is_low) prof.edge[s_idx] - wc else wc - prof.edge[s_idx];
        if (dep < 0.40 or bumpBlocked(side, sf_v, wc)) {
            s_idx += 1;
            continue;
        }
        const s0 = s_idx;
        var s1 = s_idx;
        var min_d = dep;
        var sum_d = dep;
        var cnt: f32 = 1.0;
        while (s1 + 1 <= 132) {
            const ns = s1 + 1;
            const nwc = wallCoordAt(side, prof, @floatFromInt(ns));
            if (@abs(nwc - wc) > 0.15 or bumpBlocked(side, @floatFromInt(ns), nwc)) break;
            const nd = if (is_low) prof.edge[ns] - nwc else nwc - prof.edge[ns];
            if (nd < 0.42) break;
            s1 = ns;
            min_d = @min(min_d, nd);
            sum_d += nd;
            cnt += 1.0;
        }
        s_idx = s1 + 1;
        const rlen = @as(f32, @floatFromInt(s1 - s0 + 1));
        if (rlen < 2.0) continue;
        const nb: usize = @max(1, @as(usize, @intFromFloat(@ceil(rlen / 5.4))));
        const bs = rlen / @as(f32, @floatFromInt(nb));
        const sdep = std.math.clamp(@min(min_d + 0.35, sum_d / cnt) - 0.16, 0.52, 2.85);
        for (0..nb) |bi| {
            const bm_s = @as(f32, @floatFromInt(s0)) + (@as(f32, @floatFromInt(bi)) + 0.5) * bs;
            const bw = std.math.clamp(bs - 0.65, 1.85, 4.95);
            const fr = sideFrame(side, bm_s, wc);
            const fy = T.floor(fr.pos.sub(fr.out.mul(sdep * 0.5)));
            const ki = @as(u32, @intFromFloat(@floor(ops.hash1(bm_s * 0.37, wc * 0.29, cfg.seed +% @as(u32, @backingInt(side)) * 71) * 6.0))) % 6;
            if (ki >= 4) try aerospace.addWallSolarBay(m, fr.pos, fy, fr.yaw, bw, sdep, is_red) else try emitSciFiModule(m, fr.pos, fy, fr.yaw, bw, sdep, ki, is_red);
        }
    }
}

fn bumpBlocked(side: WallSide, s: f32, wc: f32) bool {
    const p = sideFrame(side, s, wc).pos;
    if (p.dist(overpass_nw) < 10.5 or p.dist(overpass_se) < 10.5 or p.dist(map.fountain.mul(1.0 / map.unit_per_m)) < 14.5 or p.dist(map.turned(map.fountain).mul(1.0 / map.unit_per_m)) < 15.5) return true;
    for (breach_defs) |bd| if (bd[1] == side and @abs(s - bd[2]) < bd[3] + 1.2) return true;
    return false;
}

fn emitSciFiModule(m: *CadMesh, wall_pos: Vec2, fy: f32, yaw: f32, width: f32, depth: f32, kind: u32, is_red: bool) !void {
    const vs = m.verts.items.len;
    const hx = width * 0.5;
    const hz = depth * 0.5;
    const zc = hz - 0.12;
    const slot_s = if (is_red) s_red_slot else s_blue_slot;
    try ops.addChamferCapBox(m, v3(0, -0.10, zc), v3(hx, 0.28, hz + 0.12), 0.04, s_base_plinth, s_wall_top);
    switch (kind) {
        0 => {
            const rt = std.math.clamp(depth * 0.24, 0.22, 0.44);
            const zf = @max(rt + 0.14, depth - rt - 0.16);
            const yl = 0.26 + rt;
            for ([_]f32{ -hx * 0.58, hx * 0.58 }) |sx| try ops.addChamferCapBox(m, v3(sx, yl * 0.5 + 0.05, zf * 0.55), v3(0.24, yl * 0.5 + 0.05, zf * 0.52 + 0.12), 0.03, s_ind_dark, s_base_curb);
            try ops.addFlangedPipe(m, &.{ v3(-hx + 0.14, yl, zf), v3(hx - 0.14, yl, zf) }, rt, 8, 1, s_pipe_hero, s_flange_lt);
            if (depth >= 0.85) try ops.addFlangedPipe(m, &.{ v3(-hx + 0.22, yl + rt * 2.05, zf * 0.55), v3(hx - 0.22, yl + rt * 2.05, zf * 0.55) }, rt * 0.76, 6, 1, s_pipe_sec, s_steel);
            for ([_]f32{ -hx * 0.42, hx * 0.42 }) |sx| try ops.addRod(m, v3(sx, yl, zf), v3(sx, yl + 0.28, -0.24), rt * 0.36, 4, true, s_steel);
        },
        1 => {
            const rh = std.math.clamp(1.15 + depth * 0.36, 1.25, 2.05);
            try ops.addBoxes(m, &.{ ops.bc(-hx + 0.16, rh * 0.5 + 0.12, zc, 0.16, rh * 0.5, hz + 0.08, 0.03, s_ind_wall, s_wall_top), ops.bc(hx - 0.16, rh * 0.5 + 0.12, zc, 0.16, rh * 0.5, hz + 0.08, 0.03, s_ind_wall, s_wall_top), ops.bc(0, rh + 0.14, zc, hx, 0.11, hz + 0.10, 0.03, s_base_curb, s_wall_top), ops.b5(0, rh * 0.5 + 0.14, zc * 0.65, hx - 0.30, rh * 0.44, hz * 0.65, s_tech, null), ops.b5(hx - 0.16, rh * 0.66, depth - 0.02, 0.025, 0.24, 0.015, slot_s, null) });
            const nf: usize = @max(4, @min(9, @as(usize, @intFromFloat(width * 1.8))));
            for (0..nf) |fi| try ops.addBox5(m, v3(((@as(f32, @floatFromInt(fi)) + 0.5) / @as(f32, @floatFromInt(nf)) - 0.5) * (width - 0.72), rh * 0.52 + 0.12, zc + hz * 0.18), v3(0.055, rh * 0.42, hz * 0.72), s_flute, s_steel);
        },
        2 => {
            const ph = std.math.clamp(1.25 + depth * 0.32, 1.35, 2.08);
            try ops.addBoxes(m, &.{ ops.bc(0, ph * 0.5 + 0.14, zc, hx * 0.88, ph * 0.5, hz * 0.88 + 0.10, 0.05, s_ind_wall, s_wall_top), ops.b5(-hx * 0.12, ph * 0.54 + 0.14, depth - 0.12, hx * 0.56, ph * 0.34, 0.08, s_tech, null), ops.b5(hx * 0.60, ph * 0.64 + 0.12, depth - 0.05, 0.03, 0.26, 0.015, slot_s, null) });
            for (0..3) |i| {
                const fi: f32 = @floatFromInt(i);
                const cx = (fi - 1.0) * (hx * 0.44);
                try ops.addBox5(m, v3(-hx * 0.12, 0.42 + fi * (ph * 0.24), depth - 0.05), v3(hx * 0.48, 0.036, 0.04), s_steel, s_steel);
                try ops.addCableDrape(m, v3(cx, ph + 0.12, zc + hz * 0.25), v3(cx, ph + 0.36, -0.22), -0.18, v3(0, 0, 0), 0.048, 5, 4, false, s_cable);
            }
        },
        3 => {
            const ph: f32 = 0.58;
            try ops.addBoxes(m, &.{ ops.bc(0, ph * 0.5 + 0.12, zc, hx * 0.92, ph * 0.5, hz * 0.92 + 0.10, 0.04, s_base_wall, s_wall_top), ops.bc(-hx * 0.50, ph + 0.56, zc * 0.72, hx * 0.34, 0.48, hz * 0.64, 0.035, s_ind_dark, s_steel), ops.b5(-hx * 0.50, ph + 0.68, zc * 0.72 + hz * 0.64, 0.03, 0.22, 0.014, slot_s, null) });
            const ax = hx * 0.28;
            const az = zc + hz * 0.10;
            for ([_]f32{ -0.28, 0.28 }) |dx| try ops.addBeam(m, v3(ax + dx, ph + 0.08, az - 0.12), v3(ax + dx, ph + 1.08, az - 0.05), 0.07, 0.07, v3(0, 0, 1), s_steel);
            const vsa = m.verts.items.len;
            const aw = @min(0.74, hx * 0.48);
            const ah = @min(0.62, depth * 0.42 + 0.22);
            try ops.addBoxes(m, &.{ ops.bc(0, 0, 0, aw, ah, 0.08, 0.025, s_steel, null), ops.b5(0, 0, 0.075, aw * 0.86, ah * 0.84, 0.03, s_tech, null) });
            ops.transformRange3D(m, vsa, v3(ax, ph + 1.18, az), 0.0, -0.44, 0.0);
        },
        else => {
            const bh = std.math.clamp(1.18 + depth * 0.26, 1.24, 1.88);
            try ops.addBoxes(m, &.{ ops.bc(0, bh * 0.5 + 0.14, zc, hx * 0.90, bh * 0.5, hz * 0.86 + 0.10, 0.04, s_ind_dark, s_ind_top), ops.bc(-hx * 0.35, bh + 0.28, zc, hx * 0.28, 0.16, hz * 0.52, 0.03, s_tech, s_steel), ops.bc(hx * 0.35, bh + 0.24, zc, hx * 0.24, 0.12, hz * 0.48, 0.025, s_base_curb, s_wall_top) });
            const nr: usize = @max(3, @min(7, @as(usize, @intFromFloat(width * 1.4))));
            for (0..nr) |ri| try ops.addBox5(m, v3(((@as(f32, @floatFromInt(ri)) + 0.5) / @as(f32, @floatFromInt(nr)) - 0.5) * (width * 0.78), bh * 0.52 + 0.14, depth - 0.12), v3(0.07, bh * 0.44, 0.08), s_steel, s_steel);
        },
    }
    ops.xformSim(m, vs, wall_pos, fy, yaw);
}

fn onWallSide(p: Vec2, side: WallSide) bool {
    return switch (side) {
        .south => p.y < 14.0,
        .north => p.y > T.size - 14.0,
        .west => p.x < 14.0,
        .east => p.x > T.size - 14.0,
    };
}
fn sideCoord(p: Vec2, side: WallSide) f32 {
    return if (side == .south or side == .north) p.x else p.y;
}

fn computeSteppedHeight(mid: Vec2, zone_a: bool, breach_id: ?u8, near_overpass: bool, d_ov: f32, bay_id: u32, cfg: params.MapArch) f32 {
    if (zone_a) {
        return ([4]f32{ 2.60, 2.75, 2.85, 2.55 })[@as(usize, @intFromFloat(@floor(ops.hash1(@as(f32, @floatFromInt(bay_id)) * 1.7, 3.1, cfg.seed + 5) * 4.0))) & 3] * std.math.clamp(cfg.outer_wall_h / 2.45, 0.88, 1.15);
    }
    if (near_overpass) return if (d_ov < 7.6) 2.25 else if (d_ov >= 8.7 and d_ov <= 10.9) 0.56 else 2.05;
    const h = ([6]f32{ 1.98, 2.24, 2.52, 2.78, 2.38, 2.10 })[@as(usize, @intFromFloat(@floor(ops.hash1(@as(f32, @floatFromInt(bay_id)) * 2.3, 7.9, cfg.seed + 19) * 6.0))) % 6] * std.math.clamp(cfg.outer_wall_h / 2.45, 0.88, 1.14);
    if (breach_id) |bid| {
        const bd = breach_defs[bid];
        const dist = @abs(sideCoord(mid, bd[1]) - bd[2]);
        const jag = (ops.hash1(mid.x * 0.43, mid.y * 0.43, cfg.seed +% bd[6]) - 0.5) * 0.20;
        if (dist <= bd[4] * 0.72) return @max(0.24, bd[5] + jag * 0.55);
        if (dist <= bd[4]) return @max(0.42, bd[5] + 0.38 + jag);
        const t = std.math.clamp((dist - bd[4]) / @max(bd[3] - bd[4], 0.5), 0.0, 1.0);
        return std.math.clamp(bd[5] + (h - bd[5]) * (if (t < 0.46) @as(f32, 0.48) else 0.80) + jag, bd[5] + 0.30, h);
    }
    return h;
}

fn resolveBreachFrame(bd: BreachDef, sn: BreachSnap, cfg: params.MapArch) BreachFrame {
    const center = if (sn.mid_dist < 4.5) sn.mid_c else if (sn.count > 0.5) sn.sum_c.mul(1.0 / sn.count) else nomPos(bd[1], bd[2]);
    const nom_out = side_outs[@backingInt(bd[1])];
    var out = if (sn.count > 0.5) sn.sum_out.norm() else nom_out.norm();
    if (out.dot(nom_out) < 0.35) out = nom_out.norm();
    var tan = if (sn.sh_a_dist < 3.5 and sn.sh_b_dist < 3.5 and sn.sh_a.dist(sn.sh_b) > 2.5) sn.sh_b.sub(sn.sh_a).norm() else if (sn.count > 0.5) sn.sum_tan.norm() else Vec2.init(out.y, -out.x);
    tan = tan.sub(out.mul(tan.dot(out))).norm();
    if (Vec2.init(-tan.y, tan.x).dot(out) < 0.0) tan = tan.mul(-1.0);
    const hg = if (sn.sh_a_dist < 3.5 and sn.sh_b_dist < 3.5) std.math.clamp(sn.sh_a.dist(sn.sh_b) * 0.5, bd[4] * 0.80, bd[3] * 0.96) else bd[4] + 0.70;
    return .{ .center = center, .tan = tan, .out = out, .yaw = std.math.atan2(tan.y, tan.x), .half_gap = hg, .floor_c = T.floor(center), .floor_a = T.floor(center.sub(tan.mul(hg))), .floor_b = T.floor(center.add(tan.mul(hg))), .wall_h = cfg.outer_wall_h, .wall_thick = cfg.outer_wall_thick, .sill_h = bd[5] };
}

fn emitSegmentBulkheads(m: *CadMesh, a_in: Vec2, b_in: Vec2, a_out: Vec2, b_out: Vec2, a_pl: Vec2, b_pl: Vec2, fa: f32, fb: f32, pl_bot_a: f32, pl_bot_b: f32, sg: SegInfo, prev_sg: SegInfo, next_sg: SegInfo, wall_cap_s: Surf, plinth_s: Surf) !void {
    for ([2]struct { SegInfo, Vec2, Vec2, Vec2, f32, f32, bool }{
        .{ prev_sg, a_in, a_out, a_pl, fa, pl_bot_a, false },
        .{ next_sg, b_in, b_out, b_pl, fb, pl_bot_b, true },
    }) |e| {
        const q0 = if (e[6]) e[1] else e[2];
        const q1 = if (e[6]) e[2] else e[1];
        const r0 = if (e[6]) e[2] else e[3];
        const r1 = if (e[6]) e[3] else e[2];
        const y0 = if (e[6]) e[4] - 0.80 else e[5];
        const y1 = if (e[6]) e[5] else e[4] - 0.80;
        const yp0 = e[4] + sg.plinth_h + (if (e[6]) @as(f32, 0.04) else 0.0);
        const yp1 = e[4] + sg.plinth_h + (if (e[6]) @as(f32, 0.0) else 0.04);
        if (!e[0].active) {
            try ops.addSimQuad(m, q0, y0, q1, y1, q1, e[4] + sg.h, q0, e[4] + sg.h, wall_cap_s);
            try ops.addSimQuad(m, r0, e[5], r1, e[5], r1, yp1, r0, yp0, plinth_s);
        } else if (sg.h > e[0].h + 0.04) {
            try ops.addSimQuad(m, q0, e[4] + e[0].h - 0.03, q1, e[4] + e[0].h - 0.03, q1, e[4] + sg.h, q0, e[4] + sg.h, wall_cap_s);
        }
        if (e[0].active and sg.plinth_h > e[0].plinth_h + 0.04) {
            try ops.addSimQuad(m, r0, e[4] + e[0].plinth_h - 0.02, r1, e[4] + e[0].plinth_h - 0.02, r1, yp1, r0, yp0, plinth_s);
        }
    }
}

const RefFloor = enum { a, b, c };
const BeamRow = struct { f32, f32, f32, f32, f32, f32, f32, f32, f32, RefFloor };
const PipeRow = struct { f32, f32, f32, RefFloor, f32, f32, f32, RefFloor, f32, Surf, Surf };
const SlabRow = struct { f32, f32, f32, f32, f32, f32, f32, f32, u32, bool };
const CableFan = struct { usize, f32, f32, f32, u32, f32, f32, f32, f32, f32, f32, f32, f32, f32, f32, f32, f32, f32, f32, usize };
const ShoulderCfg = struct { dyaw: f32, t_s: f32, t_d: f32, t_w: f32, t_h: f32, t_r: f32, r_s: f32, r_d: f32, r_y: f32, r_l: f32, r_h: f32, s_hi: u32, s_lo: u32, d_floor: f32 = 0.0, sec_r: ?struct { f32, f32, f32, f32, f32, u32, u32 } = null };

fn emitIBeams(m: *CadMesh, bf: BreachFrame, specs: []const BeamRow) !void {
    for (specs) |b| {
        const fy = @as([3]f32, .{ bf.floor_a, bf.floor_b, bf.floor_c })[@backingInt(b[9])];
        try ops.ibm(m, bf.worldAt(b[0], b[1], fy + b[2]), bf.worldAt(b[3], b[4], fy + b[5]), b[6], b[7], b[8], s_steel);
    }
}

fn emitSpanPipes(m: *CadMesh, bf: BreachFrame, specs: []const PipeRow, use_xy: bool) !void {
    for (specs) |p| {
        const y0 = (if (use_xy) bf.floorAt(p[0], p[1]) else if (p[3] == .a) bf.floor_a else bf.floor_b) + p[2];
        const y1 = (if (use_xy) bf.floorAt(p[4], p[5]) else if (p[7] == .a) bf.floor_a else bf.floor_b) + p[6];
        try ops.addFlangedPipe(m, &.{ bf.worldAt(p[0], p[1], y0), bf.worldAt(p[4], p[5], y1) }, p[8], 6, 1, p[9], p[10]);
    }
}

fn emitCableFan(m: *CadMesh, bf: BreachFrame, seed: u32, c: CableFan) !void {
    const w_out = ops.s2w(bf.out);
    const half_n = @as(f32, @floatFromInt(c[0] - 1)) * 0.5;
    for (0..c[0]) |ci| {
        const fc = @as(f32, @floatFromInt(ci)) - half_n;
        const h1 = ops.hash1(@as(f32, @floatFromInt(ci)) * c[2], c[3], seed + c[4]);
        try ops.addCableDrape(m, bf.worldAt(-c[1], c[5] + fc * c[6], bf.floor_a + c[9] + fc * c[10]), bf.worldAt(c[1], c[7] + fc * c[8], bf.floor_b + c[11] + fc * c[12]), c[13] + c[14] * h1 + @abs(fc) * c[15], w_out.mul(c[16] + c[17] * h1), c[18], c[19], 4, false, s_cable);
    }
}

fn finishShoulder(m: *CadMesh, bf: BreachFrame, seed: u32, vs: usize, s_sh: f32, sd: f32, c: ShoulderCfg) !void {
    const fy = bf.floorAt(s_sh, c.d_floor);
    m.transformRange(vs, bf.worldAt(s_sh, 0.0, fy), bf.yaw + sd * c.dyaw);
    const v_tw = m.verts.items.len;
    try ops.addTrapezoidButtress(m, c.t_w, -0.55, c.t_h, 0.40, -c.t_r, -0.28, s_ind_dark, s_ind_dark);
    m.transformRange(v_tw, bf.worldAt(s_sh - sd * c.t_s, c.t_d, bf.floorAt(s_sh - sd * c.t_s, c.t_d)), bf.yaw + sd * 0.92);
    try addRebar(m, bf.worldAt(s_sh - sd * c.r_s, c.r_d, fy + bf.wall_h * c.r_y), ops.s2w(bf.tan).mul(-sd), ops.s2w(bf.out), c.r_l, c.r_h, seed +% @as(u32, if (sd > 0) c.s_hi else c.s_lo));
    if (c.sec_r) |sr| try addRebar(m, bf.worldAt(s_sh - sd * sr[0], sr[1], fy + bf.wall_h * sr[2]), ops.s2w(bf.tan).mul(-sd), ops.s2w(bf.out), sr[3], sr[4], seed +% @as(u32, if (sd > 0) sr[5] else sr[6]));
}

fn emitSlabs(m: *CadMesh, bf: BreachFrame, seed: u32, specs: []const SlabRow, s_scale: f32, y_flip: bool) !void {
    for (specs) |sl| try addTiltedSlab(m, bf.simAt(sl[0] * s_scale, sl[1]), sl[2], sl[3], sl[4], bf.yaw + sl[5] * s_scale, sl[6], sl[7] * (if (y_flip) s_scale else 1.0), seed +% sl[8], sl[9]);
}

const std_cfgs = [3]struct { Surf, f32, f32, f32, f32, f32, f32, f32, f32, f32, f32, f32, f32, f32, bool, ShoulderCfg, f32, f32, usize, u32 }{
    .{ s_ind_top, 0.74, -0.64, 0.46, -0.30, 0.46, 0.30, 0.54, 0.05, 0.25, 0.25, -0.15, 0.40, 0.04, false, .{ .dyaw = 0.04, .t_s = 0.45, .t_d = 0.30, .t_w = 1.15, .t_h = 0.48, .t_r = 1.55, .r_s = 0.52, .r_d = 0.05, .r_y = 0.62, .r_l = 1.35, .r_h = 0.96, .s_hi = 71, .s_lo = 97 }, 1.05, 2.4, 6, 199 },
    .{ s_ind_cap, 0.76, -0.72, 0.46, -0.30, 0.46, 0.30, 0.54, 0.05, 0.28, 0.28, -0.15, 0.40, 0.04, false, .{ .dyaw = 0.04, .t_s = 0.50, .t_d = 0.35, .t_w = 1.05, .t_h = 0.48, .t_r = 1.65, .r_s = 0.58, .r_d = 0.05, .r_y = 0.62, .r_l = 1.65, .r_h = 1.12, .s_hi = 23, .s_lo = 47 }, 1.55, 2.5, 7, 163 },
    .{ s_ind_cap, 0.70, -0.92, 0.72, 0.0, 0.32, 0.0, 0.54, 0.05, 0.84, 0.76, 0.22, 0.46, 0.04, true, .{ .dyaw = 0.04, .t_s = 0.45, .t_d = 0.35, .t_w = 0.95, .t_h = 0.44, .t_r = 1.55, .r_s = 0.72, .r_d = 0.05, .r_y = 0.74, .r_l = 1.45, .r_h = 0.92, .s_hi = 31, .s_lo = 61 }, 1.55, 2.5, 7, 179 },
};
const std_fans = [3]CableFan{
    .{ 3, 0.25, 3.1, 2.3, 131, 0.12, 0.24, 0.20, 0.22, 1.64, 0.09, 1.56, -0.08, 0.62, 0.35, 0.0, 0.24, 0.20, 0.046, 6 },
    .{ 4, 0.35, 3.3, 1.9, 83, 0.20, 0.28, 0.28, 0.24, 1.68, 0.10, 1.62, -0.08, 0.68, 0.42, 0.14, 0.32, 0.28, 0.048, 7 },
    .{ 4, 0.30, 2.7, 3.5, 97, 0.18, 0.26, 0.24, 0.24, 0.78, 0.08, 0.74, -0.07, 0.56, 0.36, 0.11, 0.28, 0.24, 0.044, 6 },
};
const std_slabs = [3][]const SlabRow{
    &.{.{ 0.3, 1.35, 1.30, 0.30, 0.92, 0.24, 0.26, -0.12, 167, true }},
    &.{ .{ -0.8, 1.55, 1.35, 0.24, 0.92, 0.22, 0.26, -0.14, 131, true }, .{ 1.1, 1.85, 1.15, 0.22, 0.80, -0.34, 0.22, 0.16, 149, false } },
    &.{.{ 0.5, 1.65, 1.40, 0.22, 0.88, 0.24, 0.24, -0.14, 151, true }},
};

fn buildStdBreach(m: *CadMesh, bf: BreachFrame, seed: u32, kind: BreachKind, is_nw: bool) !void {
    const wh = bf.wall_h;
    const asym: f32 = if (is_nw) -1.0 else 1.0;
    const ki: usize = switch (kind) {
        .clean_break => 0,
        .jagged_rebar => 1,
        .parapet_v => 2,
        else => unreachable,
    };
    const sc = std_cfgs[ki];
    const s_sh: f32 = if (kind == .clean_break) @max(2.4, bf.half_gap - 0.55) else bf.half_gap;
    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const vs = m.verts.items.len;
        const y2 = if (sc[14]) wh * sc[9] - (if (sd * asym > 0) @as(f32, 0.14) else 0.0) else wh * sc[9] - 0.15;
        const hy2 = if (sc[14]) sc[11] else wh * sc[9] + 0.15;
        try ops.addBoxes(m, &.{ ops.bc(0, wh * sc[3] + sc[4], 0, sc[1], wh * sc[5] + sc[6], bf.wall_thick * sc[7], sc[8], s_ind_wall, sc[0]), ops.bc(sd * sc[2], y2, if (sc[14]) -0.06 else if (ki == 0) -0.10 else -0.12, if (sc[14]) sc[10] else -sc[2] - (if (ki == 0) @as(f32, 0.12) else 0.17), hy2, bf.wall_thick * sc[12], sc[13], s_ind_dark, if (sc[14]) s_ind_cap else null) });
        try finishShoulder(m, bf, seed, vs, sd * s_sh, sd, sc[15]);
    }
    const ib0 = [2]BeamRow{ .{ -s_sh - 0.1, 0.12, 1.72, -0.9, 0.38, 1.44, 0.20, 0.26, 0.040, .a }, .{ s_sh + 0.1, -0.10, 1.65, 1.0, 0.28, 1.48, 0.18, 0.24, 0.038, .b } };
    const ib1 = [3]BeamRow{ .{ -s_sh - 0.2, 0.15, 1.85, -1.15, 0.55, 1.48, 0.22, 0.28, 0.042, .a }, .{ s_sh + 0.2, -0.10, 1.92, 1.25, 0.28, 1.78, 0.22, 0.28, 0.042, .b }, .{ -s_sh - 0.1, -0.35, 1.12, -1.55, 0.15, 0.96, 0.18, 0.22, 0.036, .a } };
    const ib2 = [1]BeamRow{.{ -s_sh * asym, 0.12, wh * 0.78, -0.7 * asym, 0.45, wh * 0.62, 0.19, 0.24, 0.038, .c }};
    try emitIBeams(m, bf, if (ki == 0) &ib0 else if (ki == 1) &ib1 else &ib2);
    var fan = std_fans[ki];
    fan[1] = s_sh - fan[1];
    if (ki == 2) {
        fan[9] *= wh;
        fan[11] *= wh;
    }
    try emitCableFan(m, bf, seed, fan);
    try emitSlabs(m, bf, seed, std_slabs[ki], if (ki == 2) asym else 1.0, ki == 2);
    try addAngularRubbleSlope(m, bf.simAt(0.0, sc[16]), bf.tan, bf.out, sc[17], 0.95 - (if (ki == 2) @as(f32, 0.05) else 0.0), sc[18], seed + sc[19]);
}

fn buildMassivePipeTrenchBreach(m: *CadMesh, bf: BreachFrame, seed: u32, is_north: bool) !void {
    const wh = bf.wall_h;
    const s_end = @max(4.6, bf.half_gap - 0.85);
    const asym: f32 = if (is_north) -1.0 else 1.0;
    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const vs = m.verts.items.len;
        try ops.addBoxes(m, &.{ ops.bc(0, wh * 0.46 - 0.35, 0, 0.95, wh * 0.46 + 0.35, bf.wall_thick * 0.56, 0.06, s_ind_wall, s_ind_cap), ops.bc(-sd * 0.88, wh * 0.27 - 0.20, -0.18, 0.72, wh * 0.27 + 0.20, bf.wall_thick * 0.44, 0.05, s_ind_dark, null), ops.b5(-sd * 0.36, 1.24, -0.26, 0.46, 1.02, 0.68, s_tech, s_steel), ops.b5(-sd * 0.64, 1.26, -0.30, 0.14, 0.96, 0.64, s_flange_lt, null) });
        try finishShoulder(m, bf, seed, vs, sd * s_end, sd, .{ .dyaw = 0.03, .t_s = 0.55, .t_d = 0.45, .t_w = 1.25, .t_h = 0.56, .t_r = 2.05, .r_s = 0.70, .r_d = 0.15, .r_y = 0.66, .r_l = 1.85, .r_h = 1.18, .s_hi = 17, .s_lo = 37, .sec_r = .{ 1.28, -0.25, 0.36, 1.35, 0.78, 59, 73 } });
    }
    const bs = (s_end - 0.6) * 2.0 / 5.0;
    for (0..5) |bi| {
        const sm = -(s_end - 0.6) + (@as(f32, @floatFromInt(bi)) + 0.5) * bs;
        const hb = ops.hash1(@as(f32, @floatFromInt(bi)) * 3.1, 2.3, seed + 41);
        const th = 0.07 + 0.09 * hb;
        const vsb = m.verts.items.len;
        try ops.addBox5(m, v3(0, (th - 0.35) * 0.5, 0), v3(bs * 0.48, (th + 0.35) * 0.5, 1.24 + 0.14 * hb), s_ind_dark, s_ind_dark);
        if ((bi & 1) == 1) try ops.addBox5(m, v3(0, th + 0.015, 0.10), v3(bs * 0.40, 0.025, 0.34), s_tech, s_tech);
        m.transformRange(vsb, bf.worldAt(sm, 0.25 + (hb - 0.5) * 0.24, bf.floorAt(sm, 0.25 + (hb - 0.5) * 0.24)), bf.yaw + (hb - 0.5) * 0.04);
    }
    const pipes = [3]struct { f32, f32, f32, f32, f32, f32, Surf, Surf, usize }{
        .{ 0.70, 0.35, 3.55, 1.24, 1.16, 0.35 * asym, s_pipe_hero, s_flange_lt, 8 },
        .{ 0.45, 0.10, 2.05, 1.82, 1.72, -0.25 * asym, s_pipe_sec, s_steel, 8 },
        .{ 0.28, -0.15, 0.85, 0.76, 0.70, 0.55 * asym, s_pipe_dk, s_steel, 6 },
    };
    const df = [9]f32{ 0.0, 0.24, 0.68, 0.96, 1.04, 0.96, 0.68, 0.24, 0.0 };
    const yf = [9]f32{ 0.0, 0.10, 0.52, 0.90, 1.00, 0.90, 0.52, 0.10, 0.0 };
    for (pipes) |pp| {
        const s_pts = [9]f32{ -(s_end + 1.45), -s_end * 0.86, -s_end * 0.62, -s_end * 0.34, pp[5], s_end * 0.34, s_end * 0.62, s_end * 0.86, s_end + 1.45 };
        var wp: [9]Vec3 = undefined;
        for (0..9) |pi| {
            const d_o = pp[1] + (pp[2] - pp[1]) * df[pi];
            wp[pi] = bf.worldAt(s_pts[pi], d_o, bf.floorAt(s_pts[pi], d_o * 0.5) + pp[3] + (pp[4] - pp[3]) * yf[pi]);
        }
        try ops.addFlangedPipe(m, &wp, pp[0], pp[8], 1, pp[6], pp[7]);
    }
    for ([3][3]f32{ .{ -s_end * 0.48, 0.82, 0.72 }, .{ 0.15 * asym, 1.04, 1.00 }, .{ s_end * 0.48, 0.82, 0.72 } }) |sp| {
        var d: [3]f32 = undefined;
        var y: [3]f32 = undefined;
        var bot: [3]f32 = undefined;
        for (pipes, 0..) |pp, k| {
            d[k] = pp[1] + (pp[2] - pp[1]) * sp[1];
            y[k] = pp[3] + (pp[4] - pp[3]) * sp[2];
            bot[k] = y[k] - pp[0];
        }
        const z1 = d[1] - d[0];
        const z3 = d[1] - d[2];
        const vs = m.verts.items.len;
        try ops.addBoxes(m, &.{ ops.bc(0, -0.45, (z1 + z3) * 0.5, 0.46, 0.82, @abs(z3 - z1) * 0.5 + 0.62, 0.05, s_ind_wall, s_ind_cap), ops.bc(0, (bot[0] + 0.14) * 0.5 - 0.10, z1, 0.44, (bot[0] + 0.14) * 0.5 + 0.10, 0.72, 0.04, s_ind_cap, null), ops.b5(0, bot[0] + 0.04, z1, 0.48, 0.06, 0.76, s_flange_lt, null), ops.b5(0, y[0] + pipes[0][0] + 0.03, z1, 0.18, 0.065, 0.58, s_flange_lt, null), ops.b5(0, bot[1] * 0.5 + 0.12, 0.0, 0.28, bot[1] * 0.5 - 0.10, 0.46, s_tech, s_steel), ops.b5(0, bot[1] + 0.03, 0.0, 0.34, 0.065, 0.54, s_steel, null), ops.b5(0, bot[2] * 0.5 + 0.05, z3, 0.32, bot[2] * 0.5 + 0.08, 0.34, s_ind_dark, s_steel) });
        for ([_]f32{ -1, 1 }) |zs| try ops.addBeam(m, v3(0, bot[0] + 0.04, z1 + zs * 0.68), v3(0, y[0] + pipes[0][0] * 0.88, z1 + zs * 0.48), 0.16, 0.09, v3(1, 0, 0), s_flange_lt);
        m.transformRange(vs, bf.worldAt(sp[0], d[1], bf.floorAt(sp[0], d[1])), bf.yaw);
    }
    const w_out = ops.s2w(bf.out);
    for (0..6) |ci| {
        const fc = @as(f32, @floatFromInt(ci)) - 2.5;
        const h1 = ops.hash1(@as(f32, @floatFromInt(ci)) * 2.9, 1.3, seed + 101);
        const h2 = ops.hash1(@as(f32, @floatFromInt(ci)) * 4.7, 5.1, seed + 139);
        try ops.addCableDrape(m, bf.worldAt(-(s_end - 0.55), 0.25 + fc * 0.24 + (h1 - 0.5) * 0.25, bf.floor_a + 2.02 + fc * 0.10 + h1 * 0.20), bf.worldAt((s_end - 0.55), 0.35 + fc * 0.22 + (h2 - 0.5) * 0.28, bf.floor_b + 1.96 - fc * 0.09 + h2 * 0.18), 0.68 + 0.44 * h1 + @abs(fc) * 0.13, w_out.mul(0.45 + h2 * 1.10), 0.048 + 0.014 * h1, 8, 4, false, s_cable);
    }
    try emitSlabs(m, bf, seed, &.{ .{ -s_end + 1.4, 1.75, 1.45, 0.26, 0.96, 0.26, 0.24, -0.14, 181, true }, .{ s_end - 1.5, 1.85, 1.35, 0.24, 0.88, -0.32, 0.22, 0.16, 193, true } }, 1.0, false);
    for ([2][2]f32{ .{ -s_end + 1.6, 223 }, .{ s_end - 1.6, 251 } }) |rb| try addAngularRubbleSlope(m, bf.simAt(rb[0], 1.55), bf.tan, bf.out, 2.1, 0.95, 5, seed + @as(u32, @intFromFloat(rb[1])));
}

fn buildWestCurvedCulvertBreach(m: *CadMesh, bf: BreachFrame, seed: u32) !void {
    const wh = bf.wall_h;
    const s_end = @max(4.4, bf.half_gap - 0.55);
    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const vs = m.verts.items.len;
        try ops.addBoxes(m, &.{ ops.bc(0, wh * 0.48 - 0.35, -1.25, 0.82, wh * 0.48 + 0.35, 1.65, 0.06, s_ind_wall, s_ind_cap), ops.bc(-sd * 0.55, wh * 0.28 - 0.25, -2.55, 0.58, wh * 0.28 + 0.25, 0.62, 0.05, s_ind_dark, null), ops.b5(-sd * 0.78, wh * 0.38 - 0.15, -0.75, 0.24, wh * 0.38 + 0.15, 1.25, s_ind_dark, null) });
        try finishShoulder(m, bf, seed, vs, sd * s_end, sd, .{ .dyaw = 0.08, .t_s = 0.55, .t_d = 0.95, .t_w = 1.15, .t_h = 0.54, .t_r = 1.85, .r_s = 0.85, .r_d = 0.85, .r_y = 0.62, .r_l = 1.65, .r_h = 1.10, .s_hi = 19, .s_lo = 43, .d_floor = 0.9 });
    }
    try ops.xformBox(m, bf.simAt(0.0, 0.35), bf.floorAt(0.0, 0.75), bf.yaw, ops.b5(0, -0.10, -0.45, s_end - 0.4, 0.22, 1.45, s_ind_dark, s_ind_dark));
    for (0..10) |ai| {
        const a0 = (@as(f32, @floatFromInt(ai)) / 10.0 - 0.5) * std.math.pi;
        const a1 = (@as(f32, @floatFromInt(ai + 1)) / 10.0 - 0.5) * std.math.pi;
        const s0 = @sin(a0) * (s_end - 0.10);
        const s1 = @sin(a1) * (s_end - 0.10);
        const d0 = 0.20 + @cos(a0) * 2.70;
        const d1 = 0.20 + @cos(a1) * 2.70;
        const h_arch: f32 = if (ai == 4 or ai == 5) 0.16 + 0.10 * ops.hash1(@as(f32, @floatFromInt(ai)) * 3.1, 1.7, seed) else if (ai == 3 or ai == 6) 1.48 + 0.28 * ops.hash1(@as(f32, @floatFromInt(ai)) * 4.3, 2.9, seed) else wh * (0.82 + 0.22 * @abs((@as(f32, @floatFromInt(ai)) + 0.5) / 10.0 - 0.5) * 2.0);
        const p0i = bf.simAt(s0, d0 - 0.55);
        const p1i = bf.simAt(s1, d1 - 0.55);
        const p0o = bf.simAt(s0, d0 + 0.45);
        const p1o = bf.simAt(s1, d1 + 0.45);
        const f0 = T.floor(p0o);
        const f1 = T.floor(p1o);
        const f_bot = @min(f0, f1) - 1.35;
        try ops.addSimQuad(m, p1o, f_bot, p0o, f_bot, p0o, f0 + h_arch, p1o, f1 + h_arch, if (ai == 4 or ai == 5) s_ind_dark else s_ind_wall);
        try ops.addSimQuad(m, p0i, f_bot, p1i, f_bot, p1i, f1 + h_arch, p0i, f0 + h_arch, s_ind_dark);
        try ops.addSimQuad(m, p0i, f0 + h_arch, p1i, f1 + h_arch, p1o, f1 + h_arch, p0o, f0 + h_arch, if (ai == 4 or ai == 5) s_ind_dark else s_ind_cap);
        if (ai == 3) {
            try ops.addSimQuad(m, p1i, f_bot, p1o, f_bot, p1o, f1 + h_arch, p1i, f1 + h_arch, s_ind_dark);
            try addRebar(m, bf.worldAt(s1, d1, f1 + h_arch * 0.72), ops.s2w(bf.tan), ops.s2w(bf.out), 1.35, 0.85, seed + 111);
        } else if (ai == 6) {
            try ops.addSimQuad(m, p0o, f_bot, p0i, f_bot, p0i, f0 + h_arch, p0o, f0 + h_arch, s_ind_dark);
            try addRebar(m, bf.worldAt(s0, d0, f0 + h_arch * 0.72), ops.s2w(bf.tan).mul(-1.0), ops.s2w(bf.out), 1.35, 0.85, seed + 127);
        }
        if (ai == 1 or ai == 3 or ai == 6 or ai == 8) {
            const vsr = m.verts.items.len;
            try ops.addTrapezoidButtress(m, 0.34, -1.25, h_arch + 0.14, 0.18, -0.78, -0.32, s_ind_cap, s_ind_cap);
            ops.xformSim(m, vsr, bf.simAt((s0 + s1) * 0.5, (d0 + d1) * 0.5 + 0.45), (f0 + f1) * 0.5, std.math.atan2(p1o.y - p0o.y, p1o.x - p0o.x));
        }
    }
    try emitIBeams(m, bf, &.{ .{ -s_end + 0.2, 1.25, 2.15, -1.6, 2.35, 1.85, 0.24, 0.32, 0.045, .c }, .{ s_end - 0.2, 1.15, 2.25, 1.8, 2.20, 1.62, 0.24, 0.32, 0.045, .c }, .{ -s_end + 0.3, 0.40, 1.50, -2.4, 0.95, 1.38, 0.20, 0.26, 0.040, .c }, .{ s_end - 0.3, 0.35, 1.60, 2.5, 1.10, 1.05, 0.20, 0.26, 0.040, .c } });
    try emitSpanPipes(m, bf, &.{ .{ -s_end - 0.5, 0.5, 1.08, .c, -2.2, 1.65, 0.92, .c, 0.32, s_pipe_sec, s_flange_lt }, .{ s_end + 0.5, 0.4, 1.18, .c, 2.4, 1.55, 1.02, .c, 0.26, s_pipe_sec, s_flange_lt }, .{ -1.2, -0.4, 0.96, .c, -0.3, 2.35, 0.72, .c, 0.22, s_pipe_sec, s_flange_lt } }, true);
    try emitCableFan(m, bf, seed, .{ 5, s_end - 0.5, 3.7, 2.1, 157, 1.35, 0.28, 1.45, 0.24, 1.95, 0.12, 1.88, -0.10, 0.85, 0.45, 0.14, 0.80, 0.40, 0.050, 7 });
    try emitSlabs(m, bf, seed, &.{ .{ -0.7, 1.95, 1.65, 0.28, 1.08, 0.18, 0.26, -0.12, 211, true }, .{ 1.4, 2.45, 1.35, 0.24, 0.92, -0.30, 0.22, 0.16, 229, true } }, 1.0, false);
    try addAngularRubbleSlope(m, bf.simAt(0.0, 1.85), bf.tan, bf.out, 3.2, 1.15, 9, seed + 241);
}

fn buildEastSlabCollapseBreach(m: *CadMesh, bf: BreachFrame, seed: u32, is_mid: bool) !void {
    const wh = bf.wall_h;
    const s_end = @max(3.6, bf.half_gap - 0.80);
    const asym: f32 = if (is_mid) -1.0 else 1.0;
    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const vs = m.verts.items.len;
        try ops.addBoxes(m, &.{ ops.bc(0, wh * 0.47 - 0.35, 0, 0.86, wh * 0.47 + 0.35, bf.wall_thick * 0.55, 0.06, s_ind_wall, s_ind_cap), ops.bc(-sd * 0.78, wh * 0.26 - 0.18, -0.16, 0.64, wh * 0.26 + 0.18, bf.wall_thick * 0.42, 0.05, s_ind_dark, null) });
        if (is_mid and sd < 0.0) try ops.addChamferCapBox(m, v3(1.10, wh * 0.86, -0.05), v3(0.92, 0.26, bf.wall_thick * 0.45), 0.04, s_ind_wall, s_ind_cap);
        try finishShoulder(m, bf, seed, vs, sd * s_end, sd, .{ .dyaw = 0.05, .t_s = 0.55, .t_d = 0.40, .t_w = 1.25, .t_h = 0.60, .t_r = 2.05, .r_s = 0.64, .r_d = 0.10, .r_y = 0.64, .r_l = 1.80, .r_h = 1.15, .s_hi = 29, .s_lo = 53, .sec_r = .{ 1.08, -0.25, 0.34, 1.25, 0.72, 67, 89 } });
    }
    try ops.xformBox(m, bf.simAt(0.0, 0.15), bf.floorAt(0.0, 0.2), bf.yaw, ops.b5(0, -0.11, 0, s_end - 0.5, 0.22, 1.18, s_ind_dark, s_ind_dark));
    try emitSlabs(m, bf, seed, &.{ .{ -1.65, 1.25, 2.05, 0.28, 1.45, 0.14, 0.44, -0.14, 120, true }, .{ 1.75, 1.55, 1.85, 0.26, 1.32, -0.24, 0.35, 0.18, 143, true }, .{ 0.15, 2.45, 1.60, 0.22, 1.12, 0.34, 0.28, 0.11, 166, true }, .{ -2.35, 1.95, 1.35, 0.22, 0.98, -0.38, 0.31, -0.18, 189, false } }, asym, true);
    try emitIBeams(m, bf, &.{ .{ -s_end - 0.2, 0.20, 1.95, -1.9, 0.95, 1.62, 0.22, 0.28, 0.042, .a }, .{ s_end + 0.2, 0.10, 1.88, 2.0, 0.85, 1.70, 0.22, 0.28, 0.042, .b }, .{ -s_end - 0.1, -0.35, 1.25, -2.3, 0.35, 1.05, 0.18, 0.22, 0.036, .a }, .{ s_end + 0.1, -0.25, 1.30, 2.2, 0.55, 0.92, 0.18, 0.22, 0.036, .b } });
    try emitSpanPipes(m, bf, &.{ .{ -s_end - 0.5, 0.10, 1.08, .a, -2.4, 0.72, 0.92, .a, 0.26, s_pipe_sec, s_flange_lt }, .{ s_end + 0.5, 0.25, 1.15, .b, 2.5, 0.95, if (is_mid) @as(f32, 0.62) else 0.98, .b, 0.21, s_pipe_dk, s_steel }, .{ -s_end - 0.4, -0.30, 1.56, .a, -2.8, 0.18, 1.44, .a, 0.16, s_pipe_sec, s_steel } }, false);
    try emitCableFan(m, bf, seed, .{ 5, s_end - 0.35, 4.1, 2.7, 197, 0.25, 0.26, 0.35, 0.24, 1.80, 0.10, 1.72, -0.09, 0.78, 0.48, 0.14, 0.65, 0.55, 0.050, 7 });
    try addAngularRubbleSlope(m, bf.simAt(0.0, 1.55), bf.tan, bf.out, 3.6, 1.10, 10, seed + 257);
}

fn addTiltedSlab(m: *CadMesh, sim_pos: Vec2, len_x: f32, thick_y: f32, width_z: f32, yaw: f32, pitch: f32, roll: f32, seed: u32, with_rebar: bool) !void {
    const vs = m.verts.items.len;
    const hx = len_x * 0.5;
    const hy = thick_y * 0.5;
    const hz = width_z * 0.5;
    try m.addBox(v3(0, 0, 0), v3(hx, hy, hz), s_ind_dark, s_ind_wall);
    try ops.addBox5(m, v3((ops.hash1(sim_pos.x * 0.3, sim_pos.y * 0.3, seed) - 0.5) * hx * 0.55, hy + 0.03, -hz * 0.16), v3(hx * 0.48, 0.04, hz * 0.44), s_ind_dark, s_ind_cap);
    if (with_rebar) for (0..3) |ri| {
        const rx = (@as(f32, @floatFromInt(ri)) - 1.0) * (hx * 0.56);
        const h1 = ops.hash1(@as(f32, @floatFromInt(ri)) * 4.1, 2.3, seed + 17);
        try ops.addRod(m, v3(rx, 0.02, hz - 0.12), v3(rx + (h1 - 0.5) * 0.14, 0.05 + h1 * 0.10, hz + 0.52 + h1 * 0.30), 0.023, 3, false, s_rebar_dk);
    };
    ops.transformRange3D(m, vs, sim3(sim_pos, T.floor(sim_pos) + @sin(@abs(pitch)) * hz * 0.36 + hy * 0.22), yaw, pitch, roll);
}

fn addAngularRubbleSlope(m: *CadMesh, center_sim: Vec2, tan_dir: Vec2, out_dir: Vec2, half_len: f32, half_dep: f32, count: usize, seed: u32) !void {
    for (0..count) |ri| {
        const fi: f32 = @floatFromInt(ri);
        const hs = (ops.hash1(fi * 3.7, 1.3, seed) - 0.5) * 2.0;
        const hd = (ops.hash1(fi * 5.9, 4.7, seed + 19) - 0.5) * 2.0;
        const sp = Vec2{ .x = center_sim.x + tan_dir.x * (hs * half_len) + out_dir.x * (hd * half_dep), .y = center_sim.y + tan_dir.y * (hs * half_len) + out_dir.y * (hd * half_dep) };
        const ts = [4]f32{ ops.hash1(fi * 1.9, 7.1, seed + 143), ops.hash1(fi * 4.7, 2.1, seed + 157), ops.hash1(fi * 6.3, 5.9, seed + 173), ops.hash1(fi * 8.1, 1.7, seed + 191) };
        const vs = m.verts.items.len;
        try ops.addBuriedShard(m, 0.21 + 0.27 * ops.hash1(fi * 7.3, 2.9, seed + 37), -0.35, 0.06 + 0.16 * ops.hash1(fi * 4.3, 8.1, seed + 53), 0.17 + 0.22 * ops.hash1(fi * 8.3, 5.3, seed + 71), ts, s_ind_dark, if ((ri & 1) == 0) s_ind_dark else s_ind_wall);
        ops.transformRange3D(m, vs, sim3(sp, T.floor(sp)), ops.hash1(fi * 6.1, 9.7, seed + 89) * std.math.tau, 0.08 + 0.24 * ops.hash1(fi * 2.3, 6.7, seed + 107), (ops.hash1(fi * 9.1, 3.3, seed + 127) - 0.5) * 0.28);
    }
}
