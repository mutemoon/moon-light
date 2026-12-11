const std = @import("std");
const math = @import("math");
const T = @import("../sim/terrain.zig");
const map = @import("../sim/map.zig");
const params = @import("params.zig");
const mesh_mod = @import("mesh.zig");
const ops = @import("ops.zig");
const contour = @import("contour.zig");
const chunker = @import("chunker.zig");
const aerospace = @import("aerospace.zig");
const sk = @import("../skeleton.zig");

const Vec2 = math.Vec2;
const Vec3 = math.Vec3;
const CadMesh = mesh_mod.CadMesh;
const Surf = mesh_mod.Surf;

const s_base_wall: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 3.2, .ao = 0.96 };
const s_base_curb: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 4.6, .v_sub = .{ 0.22, 0.78 }, .ao = 0.99, .edge = 0.62 };
const s_wall_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 7.5, .v_sub = .{ 0.22, 0.78 }, .ao = 0.99, .edge = 0.56 };
const s_base_plinth: Surf = .{ .mat = .stone, .band = .concrete_panel, .u_scale = 3.2, .ao = 0.90 };
const s_ind_wall: Surf = .{ .mat = .clay, .band = .ruin_concrete, .u_scale = 2.6, .ao = 0.93 };
const s_ind_dark: Surf = .{ .mat = .stone, .band = .ruin_concrete, .u_scale = 2.4, .ao = 0.87 };
const s_ind_cap: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 4.5, .v_sub = .{ 0.22, 0.78 }, .ao = 0.96, .edge = 0.62 };
const s_ind_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 6.5, .v_sub = .{ 0.22, 0.78 }, .ao = 0.96, .edge = 0.58 };
const s_flute: Surf = .{ .mat = .wood, .band = .fluted_steel, .u_scale = 1.4, .ao = 0.88 };
const s_tech: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.4, .ao = 0.80 };
const s_steel: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.3, .ao = 0.91 };
const s_rebar_dk: Surf = .{ .mat = .soot, .band = .structural_steel, .u_scale = 0.8, .ao = 0.84, .edge = 0.60 };
const s_rebar_lt: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.8, .ao = 0.84, .edge = 0.62 };
const s_pipe_hero: Surf = .{ .mat = .clay, .band = .industrial_pipe, .u_scale = 1.6, .ao = 0.98, .rough_override = 0.46, .metal_override = 0.28, .edge = 0.68 };
const s_pipe_sec: Surf = .{ .mat = .hemp, .band = .industrial_pipe, .u_scale = 1.5, .ao = 0.94, .rough_override = 0.42, .metal_override = 0.40, .edge = 0.62 };
const s_flange_lt: Surf = .{ .mat = .clay, .band = .structural_steel, .u_scale = 1.2, .ao = 0.98, .rough_override = 0.42, .metal_override = 0.34, .edge = 0.72 };
const s_pipe_dk: Surf = .{ .mat = .wood, .band = .industrial_pipe, .u_scale = 1.5, .ao = 0.86 };
const s_cable: Surf = .{ .mat = .soot, .band = null, .ao = 0.82, .rough_override = 0.40, .metal_override = 0.28 };
const s_blue_slot: Surf = .{ .mat = .lumen, .band = null, .ao = 1.00 };
const s_red_slot: Surf = .{ .mat = .ms_crimson, .band = null, .ao = 1.00 };

const overpass_nw = Vec2{ .x = 13.5, .y = 134.5 };
const overpass_se = Vec2{ .x = 134.5, .y = 13.5 };

const bastion_spots = [4]Vec2{
    .{ .x = -4.5, .y = 47.0 },
    .{ .x = 47.0, .y = -4.5 },
    .{ .x = 101.0, .y = 152.5 },
    .{ .x = 152.5, .y = 101.0 },
};

const cupola_spots = [3]Vec2{
    .{ .x = 120.5, .y = 145.2 },
    .{ .x = 129.6, .y = 145.4 },
    .{ .x = 145.2, .y = 124.5 },
};

const WallSide = enum { south, north, west, east };

const BreachKind = enum {
    pipe_trench,
    west_culvert,
    jagged_rebar,
    east_slab_collapse,
    parapet_v,
    clean_break,
};

const BreachDef = struct {
    kind: BreachKind,
    side: WallSide,
    center_coord: f32,
    half_span: f32,
    core_half: f32,
    sill_h: f32,
    nom_pos: Vec2,
    nom_out: Vec2,
    seed_off: u32,
};

const breach_defs = [10]BreachDef{
    .{
        .kind = .pipe_trench,
        .side = .south,
        .center_coord = 84.0,
        .half_span = 10.2,
        .core_half = 7.2,
        .sill_h = 0.50,
        .nom_pos = .{ .x = 84.0, .y = 5.6 },
        .nom_out = .{ .x = 0.0, .y = -1.0 },
        .seed_off = 103,
    },
    .{
        .kind = .pipe_trench,
        .side = .north,
        .center_coord = 64.0,
        .half_span = 10.2,
        .core_half = 7.2,
        .sill_h = 0.52,
        .nom_pos = .{ .x = 64.0, .y = 142.4 },
        .nom_out = .{ .x = 0.0, .y = 1.0 },
        .seed_off = 211,
    },
    .{
        .kind = .west_culvert,
        .side = .west,
        .center_coord = 75.0,
        .half_span = 8.6,
        .core_half = 5.7,
        .sill_h = 0.56,
        .nom_pos = .{ .x = 5.6, .y = 75.0 },
        .nom_out = .{ .x = -1.0, .y = 0.0 },
        .seed_off = 307,
    },
    .{
        .kind = .jagged_rebar,
        .side = .west,
        .center_coord = 105.0,
        .half_span = 4.8,
        .core_half = 2.9,
        .sill_h = 0.30,
        .nom_pos = .{ .x = 5.6, .y = 105.0 },
        .nom_out = .{ .x = -1.0, .y = 0.0 },
        .seed_off = 409,
    },
    .{
        .kind = .east_slab_collapse,
        .side = .east,
        .center_coord = 46.0,
        .half_span = 6.8,
        .core_half = 4.5,
        .sill_h = 0.56,
        .nom_pos = .{ .x = 143.2, .y = 46.0 },
        .nom_out = .{ .x = 1.0, .y = 0.0 },
        .seed_off = 521,
    },
    .{
        .kind = .east_slab_collapse,
        .side = .east,
        .center_coord = 78.0,
        .half_span = 6.8,
        .core_half = 4.5,
        .sill_h = 0.58,
        .nom_pos = .{ .x = 143.2, .y = 78.0 },
        .nom_out = .{ .x = 1.0, .y = 0.0 },
        .seed_off = 631,
    },
    .{
        .kind = .parapet_v,
        .side = .south,
        .center_coord = 106.5,
        .half_span = 3.8,
        .core_half = 2.2,
        .sill_h = 0.48,
        .nom_pos = .{ .x = 106.5, .y = 5.6 },
        .nom_out = .{ .x = 0.0, .y = -1.0 },
        .seed_off = 743,
    },
    .{
        .kind = .parapet_v,
        .side = .north,
        .center_coord = 41.5,
        .half_span = 3.8,
        .core_half = 2.2,
        .sill_h = 0.52,
        .nom_pos = .{ .x = 41.5, .y = 142.4 },
        .nom_out = .{ .x = 0.0, .y = 1.0 },
        .seed_off = 857,
    },
    .{
        .kind = .clean_break,
        .side = .south,
        .center_coord = 66.5,
        .half_span = 4.2,
        .core_half = 2.7,
        .sill_h = 0.25,
        .nom_pos = .{ .x = 66.5, .y = 5.6 },
        .nom_out = .{ .x = 0.0, .y = -1.0 },
        .seed_off = 919,
    },
    .{
        .kind = .clean_break,
        .side = .north,
        .center_coord = 81.5,
        .half_span = 4.2,
        .core_half = 2.7,
        .sill_h = 0.25,
        .nom_pos = .{ .x = 81.5, .y = 142.4 },
        .nom_out = .{ .x = 0.0, .y = 1.0 },
        .seed_off = 977,
    },
};

const SideProfile = struct {
    edge: [149]f32,
    base_c: f32,
    lane_c: f32,
    corn_c: f32,
    step_base: f32,
    step_corn: f32,
};

const SegInfo = struct {
    active: bool = false,
    zone_a: bool = false,
    is_red: bool = false,
    near_bastion: bool = false,
    near_overpass: bool = false,
    breach_id: ?u8 = null,
    seg_len: f32 = 0.0,
    bay_id: u32 = 0,
    h: f32 = 2.45,
    plinth_h: f32 = 0.65,
    mid: Vec2 = .{},
    mid_c: Vec2 = .{},
    n_out: Vec2 = .{ .x = 0, .y = 1 },
    yaw: f32 = 0.0,
};

const BreachSnap = struct {
    sum_c: Vec2 = .{},
    sum_out: Vec2 = .{},
    sum_tan: Vec2 = .{},
    count: f32 = 0.0,
    sh_a: Vec2 = .{},
    sh_a_dist: f32 = 1e9,
    sh_b: Vec2 = .{},
    sh_b_dist: f32 = 1e9,
    mid_c: Vec2 = .{},
    mid_dist: f32 = 1e9,
};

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

    fn simAt(bf: BreachFrame, s_along: f32, d_out: f32) Vec2 {
        return .{
            .x = bf.center.x + bf.tan.x * s_along + bf.out.x * d_out,
            .y = bf.center.y + bf.tan.y * s_along + bf.out.y * d_out,
        };
    }

    fn worldAt(bf: BreachFrame, s_along: f32, d_out: f32, y_up: f32) Vec3 {
        return chunker.simToWorld(bf.simAt(s_along, d_out), y_up);
    }

    fn floorAt(bf: BreachFrame, s_along: f32, d_out: f32) f32 {
        return T.floor(bf.simAt(s_along, d_out));
    }

    fn wTan(bf: BreachFrame) Vec3 {
        return Vec3.init(bf.tan.x, 0, -bf.tan.y);
    }

    fn wOut(bf: BreachFrame) Vec3 {
        return Vec3.init(bf.out.x, 0, -bf.out.y);
    }
};

pub fn buildPerimeterRing(gpa: std.mem.Allocator, m: *CadMesh, loop: contour.Loop, cfg: params.MapArch) !void {
    if (loop.pts.len < 8) return;

    const prof_s = scanSideProfile(.south);
    const prof_n = scanSideProfile(.north);
    const prof_w = scanSideProfile(.west);
    const prof_e = scanSideProfile(.east);

    var raw_rect: std.ArrayList(Vec2) = .empty;
    defer raw_rect.deinit(gpa);
    try buildRectilinearCornerPoints(gpa, &raw_rect, prof_s, prof_n, prof_w, prof_e);

    var sub_pts: std.ArrayList(Vec2) = .empty;
    defer sub_pts.deinit(gpa);
    for (0..raw_rect.items.len) |idx| {
        const pa = raw_rect.items[idx];
        const pb = raw_rect.items[(idx + 1) % raw_rect.items.len];
        const slen = pa.dist(pb);
        const pieces: usize = if (slen <= 3.6) 1 else @max(1, @as(usize, @intFromFloat(@ceil(slen / 2.10))));
        for (0..pieces) |k| {
            const frac = @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(pieces));
            try sub_pts.append(gpa, .{
                .x = pa.x + (pb.x - pa.x) * frac,
                .y = pa.y + (pb.y - pa.y) * frac,
            });
        }
    }

    const pts = sub_pts.items;
    const n = pts.len;
    if (n < 8) return;

    const wt = cfg.outer_wall_thick;
    const outer_wall = try contour.offsetLoop(gpa, pts, wt);
    defer gpa.free(outer_wall);
    const outer_plinth_a = try contour.offsetLoop(gpa, pts, wt + 0.36);
    defer gpa.free(outer_plinth_a);
    const outer_plinth_b = try contour.offsetLoop(gpa, pts, wt + 0.42);
    defer gpa.free(outer_plinth_b);
    const inner_curb = try contour.offsetLoop(gpa, pts, -0.04);
    defer gpa.free(inner_curb);
    const cope_in = try contour.offsetLoop(gpa, pts, 0.0);
    defer gpa.free(cope_in);
    const cope_out = try contour.offsetLoop(gpa, pts, wt + 0.16);
    defer gpa.free(cope_out);
    const recess_in = try contour.offsetLoop(gpa, pts, 0.12);
    defer gpa.free(recess_in);
    const recess_out = try contour.offsetLoop(gpa, pts, wt - 0.12);
    defer gpa.free(recess_out);

    const floor_in = try gpa.alloc(f32, n);
    defer gpa.free(floor_in);
    const floor_min = try gpa.alloc(f32, n);
    defer gpa.free(floor_min);
    for (0..n) |k| {
        const fi = T.floor(pts[k]);
        const fo = T.floor(outer_wall[k]);
        const fp = T.floor(outer_plinth_b[k]);
        floor_in[k] = fi;
        floor_min[k] = @min(fi, @min(fo, fp));
    }

    const blue_fnt = map.fountain.mul(1.0 / map.unit_per_m);
    const red_fnt = map.turned(map.fountain).mul(1.0 / map.unit_per_m);
    const blue_clr = cfg.blue_cloister_r + 0.55;
    const red_clr = cfg.red_citadel_r + 2.50;

    const segs = try gpa.alloc(SegInfo, n);
    defer gpa.free(segs);
    var snaps: [breach_defs.len]BreachSnap = @splat(.{});

    var arc_acc: f32 = 0.0;
    for (0..n) |idx| {
        const nxt = (idx + 1) % n;
        const a_in = pts[idx];
        const b_in = pts[nxt];
        const a_out = outer_wall[idx];
        const b_out = outer_wall[nxt];
        const slen = a_in.dist(b_in);
        const mid = Vec2{ .x = (a_in.x + b_in.x) * 0.5, .y = (a_in.y + b_in.y) * 0.5 };
        const mid_c = Vec2{
            .x = (a_in.x + b_in.x + a_out.x + b_out.x) * 0.25,
            .y = (a_in.y + b_in.y + a_out.y + b_out.y) * 0.25,
        };
        const n_out = contour.leftNormal(a_in, b_in);
        const seg_tan = if (slen > 1e-4) Vec2.init((b_in.x - a_in.x) / slen, (b_in.y - a_in.y) / slen) else Vec2.init(1, 0);
        const seg_yaw = std.math.atan2(b_in.y - a_in.y, b_in.x - a_in.x);

        const zone_a = T.built(mid.sub(n_out.mul(2.5))) > 0.35;
        const is_red = (mid.x + mid.y) > T.size;

        const in_blue_fnt = mid.dist(blue_fnt) < blue_clr or a_in.dist(blue_fnt) < blue_clr - 0.6 or b_in.dist(blue_fnt) < blue_clr - 0.6;
        const in_red_fnt = mid.dist(red_fnt) < red_clr or a_in.dist(red_fnt) < red_clr - 0.6 or b_in.dist(red_fnt) < red_clr - 0.6;
        const d_ov_nw = mid.dist(overpass_nw);
        const d_ov_se = mid.dist(overpass_se);
        const d_ov = @min(d_ov_nw, d_ov_se);
        const in_ov_portal = cfg.overpass_enable and (d_ov < 5.65 or @min(a_in.dist(overpass_nw), a_in.dist(overpass_se)) < 5.20 or @min(b_in.dist(overpass_nw), b_in.dist(overpass_se)) < 5.20);
        const near_overpass = cfg.overpass_enable and d_ov < 12.6;

        var near_bastion = false;
        for (bastion_spots) |bp| {
            if (mid.dist(bp) < 5.5) near_bastion = true;
        }
        for (cupola_spots) |cp| {
            if (mid.dist(cp) < 4.2) near_bastion = true;
        }

        const bay_step: f32 = if (zone_a) 6.4 else 6.2;
        const bay_id: u32 = @intFromFloat(@floor(arc_acc / bay_step));

        var breach_id: ?u8 = null;
        var in_blasted_core = false;
        if (!zone_a) {
            for (breach_defs, 0..) |bd, bi| {
                if (onWallSide(mid, bd.side)) {
                    const coord = sideCoord(mid, bd.side);
                    const rel = coord - bd.center_coord;
                    const rel_abs = @abs(rel);
                    if (rel_abs <= bd.half_span) {
                        breach_id = @intCast(bi);
                        in_blasted_core = switch (bd.kind) {
                            .pipe_trench => rel_abs < bd.core_half * 0.85,
                            .west_culvert => rel_abs < bd.core_half * 0.90,
                            .east_slab_collapse => rel_abs < bd.core_half * 0.78,
                            .clean_break => rel_abs < bd.core_half * 0.92,
                            .jagged_rebar, .parapet_v => false,
                        };
                        var sn = &snaps[bi];
                        sn.sum_c = sn.sum_c.add(mid_c);
                        sn.sum_out = sn.sum_out.add(n_out);
                        sn.sum_tan = sn.sum_tan.add(seg_tan);
                        sn.count += 1.0;

                        if (rel_abs < sn.mid_dist) {
                            sn.mid_dist = rel_abs;
                            sn.mid_c = mid_c;
                        }
                        const sh_target = bd.core_half + 0.75;
                        const d_a = @abs(rel + sh_target);
                        if (d_a < sn.sh_a_dist) {
                            sn.sh_a_dist = d_a;
                            sn.sh_a = mid_c;
                        }
                        const d_b = @abs(rel - sh_target);
                        if (d_b < sn.sh_b_dist) {
                            sn.sh_b_dist = d_b;
                            sn.sh_b = mid_c;
                        }
                        break;
                    }
                }
            }
        }

        const active = (slen >= 0.05) and !in_blue_fnt and !in_red_fnt and !in_ov_portal and !in_blasted_core;

        const h_seg = computeSteppedHeight(mid, zone_a, breach_id, near_overpass, d_ov, bay_id, cfg);
        const plinth_h: f32 = if (zone_a)
            0.65
        else if (breach_id != null)
            @min(0.68, @max(0.28, h_seg * 0.62))
        else
            0.70;

        segs[idx] = .{
            .active = active,
            .zone_a = zone_a,
            .is_red = is_red,
            .near_bastion = near_bastion,
            .near_overpass = near_overpass,
            .breach_id = breach_id,
            .seg_len = slen,
            .bay_id = bay_id,
            .h = h_seg,
            .plinth_h = plinth_h,
            .mid = mid,
            .mid_c = mid_c,
            .n_out = n_out,
            .yaw = seg_yaw,
        };
        arc_acc += slen;
    }

    var u_acc: f32 = 0.0;
    var u_top_acc: f32 = 0.0;
    var joint_acc_a: f32 = 2.0;
    var pil_acc_a: f32 = 3.6;
    var joint_acc_b: f32 = 1.8;
    var butt_acc_b: f32 = 2.7;
    var alcove_acc_b: f32 = 8.0;
    var clamp_acc_b: f32 = 1.5;

    for (0..n) |idx| {
        const sg = segs[idx];
        if (!sg.active) {
            joint_acc_a = 2.0;
            pil_acc_a = 3.6;
            joint_acc_b = 1.8;
            butt_acc_b = 2.4;
            continue;
        }
        const prev_i = (idx + n - 1) % n;
        const next_i = (idx + 1) % n;
        const prev_sg = segs[prev_i];
        const next_sg = segs[next_i];

        const a_in = pts[idx];
        const b_in = pts[next_i];
        const a_out = outer_wall[idx];
        const b_out = outer_wall[next_i];
        const fa = floor_in[idx];
        const fb = floor_in[next_i];
        const fma = floor_min[idx];
        const fmb = floor_min[next_i];
        const du = sg.seg_len / 10.2;
        const ua = u_acc;
        const ub = u_acc + du;
        const du_top = sg.seg_len / 16.0;
        const ua_top = u_top_acc;
        const ub_top = u_top_acc + du_top;
        const ua_flute = u_acc * 4.5;
        const ub_flute = ub * 4.5;

        if (sg.zone_a) {
            const apl = outer_plinth_a[idx];
            const bpl = outer_plinth_a[next_i];
            const aic = inner_curb[idx];
            const bic = inner_curb[next_i];
            const aci = cope_in[idx];
            const bci = cope_in[next_i];
            const aco = cope_out[idx];
            const bco = cope_out[next_i];
            const ari = recess_in[idx];
            const bri = recess_in[next_i];
            const aro = recess_out[idx];
            const bro = recess_out[next_i];

            const pl_top_a = fa + sg.plinth_h;
            const pl_top_b = fb + sg.plinth_h;
            const pl_bot_a = fma - 1.65;
            const pl_bot_b = fmb - 1.65;

            try m.addQuadUV(
                chunker.simToWorld(bpl, pl_bot_b),
                chunker.simToWorld(apl, pl_bot_a),
                chunker.simToWorld(apl, pl_top_a),
                chunker.simToWorld(bpl, pl_top_b),
                ua,
                ub,
                s_base_plinth,
            );
            try m.addQuadUV(
                chunker.simToWorld(a_out, pl_top_a + 0.04),
                chunker.simToWorld(b_out, pl_top_b + 0.04),
                chunker.simToWorld(bpl, pl_top_b),
                chunker.simToWorld(apl, pl_top_a),
                ua,
                ub,
                s_base_curb,
            );

            const curb_h: f32 = 0.24;
            try m.addQuadUV(
                chunker.simToWorld(aic, fa - 0.55),
                chunker.simToWorld(bic, fb - 0.55),
                chunker.simToWorld(bic, fb + curb_h),
                chunker.simToWorld(aic, fa + curb_h),
                ua,
                ub,
                s_base_plinth,
            );
            try m.addQuadUV(
                chunker.simToWorld(aic, fa + curb_h),
                chunker.simToWorld(bic, fb + curb_h),
                chunker.simToWorld(b_in, fb + curb_h + 0.04),
                chunker.simToWorld(a_in, fa + curb_h + 0.04),
                ua,
                ub,
                s_base_curb,
            );

            const band_lo = sg.h - 0.68;
            const band_hi = sg.h - 0.28;
            try m.addQuadUV(
                chunker.simToWorld(a_in, fa + curb_h),
                chunker.simToWorld(b_in, fb + curb_h),
                chunker.simToWorld(b_in, fb + band_lo),
                chunker.simToWorld(a_in, fa + band_lo),
                ua,
                ub,
                s_base_wall,
            );
            try m.addQuadUV(
                chunker.simToWorld(b_out, pl_top_b),
                chunker.simToWorld(a_out, pl_top_a),
                chunker.simToWorld(a_out, fa + band_lo),
                chunker.simToWorld(b_out, fb + band_lo),
                ua,
                ub,
                s_base_wall,
            );

            try m.addQuadUV(
                chunker.simToWorld(a_in, fa + band_lo),
                chunker.simToWorld(b_in, fb + band_lo),
                chunker.simToWorld(bri, fb + band_lo),
                chunker.simToWorld(ari, fa + band_lo),
                ua,
                ub,
                s_tech,
            );
            try m.addQuadUV(
                chunker.simToWorld(aro, fa + band_lo),
                chunker.simToWorld(bro, fb + band_lo),
                chunker.simToWorld(b_out, fb + band_lo),
                chunker.simToWorld(a_out, fa + band_lo),
                ua,
                ub,
                s_tech,
            );
            try m.addQuadUV(
                chunker.simToWorld(ari, fa + band_lo),
                chunker.simToWorld(bri, fb + band_lo),
                chunker.simToWorld(bri, fb + band_hi),
                chunker.simToWorld(ari, fa + band_hi),
                ua_flute,
                ub_flute,
                s_flute,
            );
            try m.addQuadUV(
                chunker.simToWorld(bro, fb + band_lo),
                chunker.simToWorld(aro, fa + band_lo),
                chunker.simToWorld(aro, fa + band_hi),
                chunker.simToWorld(bro, fb + band_hi),
                ua_flute,
                ub_flute,
                s_flute,
            );

            try m.addQuadUV(
                chunker.simToWorld(ari, fa + band_hi),
                chunker.simToWorld(bri, fb + band_hi),
                chunker.simToWorld(bci, fb + band_hi),
                chunker.simToWorld(aci, fa + band_hi),
                ua,
                ub,
                s_base_plinth,
            );
            try m.addQuadUV(
                chunker.simToWorld(aco, fa + band_hi),
                chunker.simToWorld(bco, fb + band_hi),
                chunker.simToWorld(bro, fb + band_hi),
                chunker.simToWorld(aro, fa + band_hi),
                ua,
                ub,
                s_base_plinth,
            );
            try m.addQuadUV(
                chunker.simToWorld(aci, fa + band_hi),
                chunker.simToWorld(bci, fb + band_hi),
                chunker.simToWorld(bci, fb + sg.h),
                chunker.simToWorld(aci, fa + sg.h),
                ua,
                ub,
                s_base_curb,
            );
            try m.addQuadUV(
                chunker.simToWorld(bco, fb + band_hi),
                chunker.simToWorld(aco, fa + band_hi),
                chunker.simToWorld(aco, fa + sg.h),
                chunker.simToWorld(bco, fb + sg.h),
                ua,
                ub,
                s_base_curb,
            );
            try m.addQuadUV(
                chunker.simToWorld(aci, fa + sg.h),
                chunker.simToWorld(bci, fb + sg.h),
                chunker.simToWorld(bco, fb + sg.h),
                chunker.simToWorld(aco, fa + sg.h),
                ua_top,
                ub_top,
                s_wall_top,
            );

            try emitSegmentBulkheads(m, a_in, b_in, a_out, b_out, apl, bpl, fa, fb, fma - 1.65, fmb - 1.65, sg, prev_sg, next_sg, s_base_curb, s_base_plinth);
            if (!prev_sg.active or !prev_sg.zone_a or @abs(sg.h - prev_sg.h) > 0.04) {
                try m.addQuad(
                    chunker.simToWorld(aco, fa + band_hi),
                    chunker.simToWorld(aci, fa + band_hi),
                    chunker.simToWorld(aci, fa + sg.h),
                    chunker.simToWorld(aco, fa + sg.h),
                    s_base_curb,
                );
            }
            if (!next_sg.active or !next_sg.zone_a or @abs(sg.h - next_sg.h) > 0.04) {
                try m.addQuad(
                    chunker.simToWorld(bci, fb + band_hi),
                    chunker.simToWorld(bco, fb + band_hi),
                    chunker.simToWorld(bco, fb + sg.h),
                    chunker.simToWorld(bci, fb + sg.h),
                    s_base_curb,
                );
            }

            const joint_step_a: f32 = 4.6;
            var sj: f32 = joint_step_a - joint_acc_a;
            while (sj <= sg.seg_len) : (sj += joint_step_a) {
                const fr = sj / sg.seg_len;
                const fy = fa + (fb - fa) * fr;
                const p_in_j = a_in.lerp(b_in, fr);
                const p_out_j = a_out.lerp(b_out, fr);
                try emitPanelJointStrip(m, p_in_j, p_out_j, fy + 0.22, fy + band_lo - 0.02, fy + sg.plinth_h + 0.02, sg.yaw);
            }
            joint_acc_a = @mod(joint_acc_a + sg.seg_len, joint_step_a);

            const pil_step_a: f32 = 8.4;
            var sp: f32 = pil_step_a - pil_acc_a;
            while (sp <= sg.seg_len) : (sp += pil_step_a) {
                const fr = sp / sg.seg_len;
                const fy = fa + (fb - fa) * fr;
                const fm_y = fma + (fmb - fma) * fr;
                const p_in_p = a_in.lerp(b_in, fr);
                const p_out_p = a_out.lerp(b_out, fr);
                try emitZoneAPilasterPair(m, p_in_p, p_out_p, fy, fm_y, sg.h, sg.yaw, sg.is_red, false);
            }
            pil_acc_a = @mod(pil_acc_a + sg.seg_len, pil_step_a);
        } else {
            const is_br = sg.breach_id != null;
            const apl = outer_plinth_b[idx];
            const bpl = outer_plinth_b[next_i];
            const aic = inner_curb[idx];
            const bic = inner_curb[next_i];

            const pl_top_a = fa + sg.plinth_h;
            const pl_top_b = fb + sg.plinth_h;
            const pl_bot_a = fma - 1.75;
            const pl_bot_b = fmb - 1.75;
            const side_s = if (is_br) s_ind_dark else s_ind_wall;
            const top_s = if (is_br) s_ind_dark else s_ind_cap;

            try m.addQuadUV(
                chunker.simToWorld(bpl, pl_bot_b),
                chunker.simToWorld(apl, pl_bot_a),
                chunker.simToWorld(apl, pl_top_a),
                chunker.simToWorld(bpl, pl_top_b),
                ua,
                ub,
                s_ind_dark,
            );
            try m.addQuadUV(
                chunker.simToWorld(a_out, pl_top_a + 0.05),
                chunker.simToWorld(b_out, pl_top_b + 0.05),
                chunker.simToWorld(bpl, pl_top_b),
                chunker.simToWorld(apl, pl_top_a),
                ua,
                ub,
                s_ind_dark,
            );

            const curb_h: f32 = if (is_br) @min(0.20, sg.h * 0.35) else 0.24;
            try m.addQuadUV(
                chunker.simToWorld(aic, fa - 0.65),
                chunker.simToWorld(bic, fb - 0.65),
                chunker.simToWorld(bic, fb + curb_h),
                chunker.simToWorld(aic, fa + curb_h),
                ua,
                ub,
                s_ind_dark,
            );
            try m.addQuadUV(
                chunker.simToWorld(aic, fa + curb_h),
                chunker.simToWorld(bic, fb + curb_h),
                chunker.simToWorld(b_in, fb + curb_h + 0.03),
                chunker.simToWorld(a_in, fa + curb_h + 0.03),
                ua,
                ub,
                s_ind_cap,
            );

            const cope_drop: f32 = if (!is_br and sg.h > 1.75) 0.22 else 0.0;
            const shaft_h = sg.h - cope_drop;
            try m.addQuadUV(
                chunker.simToWorld(a_in, fa + curb_h - 0.02),
                chunker.simToWorld(b_in, fb + curb_h - 0.02),
                chunker.simToWorld(b_in, fb + shaft_h),
                chunker.simToWorld(a_in, fa + shaft_h),
                ua,
                ub,
                side_s,
            );
            try m.addQuadUV(
                chunker.simToWorld(b_out, pl_top_b - 0.02),
                chunker.simToWorld(a_out, pl_top_a - 0.02),
                chunker.simToWorld(a_out, fa + shaft_h),
                chunker.simToWorld(b_out, fb + shaft_h),
                ua,
                ub,
                side_s,
            );

            if (cope_drop > 0.01) {
                const aci = cope_in[idx];
                const bci = cope_in[next_i];
                const aco = cope_out[idx];
                const bco = cope_out[next_i];
                const ki_a = a_in.lerp(aci, 0.56);
                const ki_b = b_in.lerp(bci, 0.56);
                const ko_a = a_out.lerp(aco, 0.62);
                const ko_b = b_out.lerp(bco, 0.62);
                try m.addQuadUV(
                    chunker.simToWorld(a_in, fa + shaft_h),
                    chunker.simToWorld(b_in, fb + shaft_h),
                    chunker.simToWorld(ki_b, fb + shaft_h),
                    chunker.simToWorld(ki_a, fa + shaft_h),
                    ua,
                    ub,
                    s_ind_dark,
                );
                try m.addQuadUV(
                    chunker.simToWorld(ko_a, fa + shaft_h),
                    chunker.simToWorld(ko_b, fb + shaft_h),
                    chunker.simToWorld(b_out, fb + shaft_h),
                    chunker.simToWorld(a_out, fa + shaft_h),
                    ua,
                    ub,
                    s_ind_dark,
                );
                try m.addQuadUV(
                    chunker.simToWorld(ki_a, fa + shaft_h),
                    chunker.simToWorld(ki_b, fb + shaft_h),
                    chunker.simToWorld(ki_b, fb + sg.h),
                    chunker.simToWorld(ki_a, fa + sg.h),
                    ua,
                    ub,
                    s_ind_cap,
                );
                try m.addQuadUV(
                    chunker.simToWorld(ko_b, fb + shaft_h),
                    chunker.simToWorld(ko_a, fa + shaft_h),
                    chunker.simToWorld(ko_a, fa + sg.h),
                    chunker.simToWorld(ko_b, fb + sg.h),
                    ua,
                    ub,
                    s_ind_cap,
                );
                try m.addQuadUV(
                    chunker.simToWorld(ki_a, fa + sg.h),
                    chunker.simToWorld(ki_b, fb + sg.h),
                    chunker.simToWorld(ko_b, fb + sg.h),
                    chunker.simToWorld(ko_a, fa + sg.h),
                    ua_top,
                    ub_top,
                    s_ind_top,
                );
                if (!prev_sg.active or prev_sg.zone_a or prev_sg.breach_id != null or @abs(sg.h - prev_sg.h) > 0.04) {
                    try m.addQuad(
                        chunker.simToWorld(ko_a, fa + shaft_h),
                        chunker.simToWorld(ki_a, fa + shaft_h),
                        chunker.simToWorld(ki_a, fa + sg.h),
                        chunker.simToWorld(ko_a, fa + sg.h),
                        s_ind_cap,
                    );
                }
                if (!next_sg.active or next_sg.zone_a or next_sg.breach_id != null or @abs(sg.h - next_sg.h) > 0.04) {
                    try m.addQuad(
                        chunker.simToWorld(ki_b, fb + shaft_h),
                        chunker.simToWorld(ko_b, fb + shaft_h),
                        chunker.simToWorld(ko_b, fb + sg.h),
                        chunker.simToWorld(ki_b, fb + sg.h),
                        s_ind_cap,
                    );
                }
            } else {
                try m.addQuadUV(
                    chunker.simToWorld(a_in, fa + sg.h),
                    chunker.simToWorld(b_in, fb + sg.h),
                    chunker.simToWorld(b_out, fb + sg.h),
                    chunker.simToWorld(a_out, fa + sg.h),
                    ua_top,
                    ub_top,
                    top_s,
                );
            }

            try emitSegmentBulkheads(m, a_in, b_in, a_out, b_out, apl, bpl, fa, fb, pl_bot_a, pl_bot_b, sg, prev_sg, next_sg, top_s, s_ind_dark);

            if (!is_br and !sg.near_overpass) {
                const joint_step_b: f32 = 4.4;
                var sj: f32 = joint_step_b - joint_acc_b;
                while (sj <= sg.seg_len) : (sj += joint_step_b) {
                    const fr = sj / sg.seg_len;
                    const fy = fa + (fb - fa) * fr;
                    try emitPanelJointStrip(m, a_in.lerp(b_in, fr), a_out.lerp(b_out, fr), fy + 0.24, fy + shaft_h - 0.02, fy + sg.plinth_h + 0.02, sg.yaw);
                }
                joint_acc_b = @mod(joint_acc_b + sg.seg_len, joint_step_b);

                if (!sg.near_bastion) {
                    const butt_step_b: f32 = 5.4;
                    var sb: f32 = butt_step_b - butt_acc_b;
                    while (sb <= sg.seg_len) : (sb += butt_step_b) {
                        const fr = sb / sg.seg_len;
                        const fy = fa + (fb - fa) * fr;
                        const fm_y = fma + (fmb - fma) * fr;
                        const p_out_b = a_out.lerp(b_out, fr);
                        try emitIndustrialCounterfort(m, p_out_b, fy, fm_y, sg.h, sg.yaw, cfg.seed +% sg.bay_id *% 17);
                    }
                    butt_acc_b = @mod(butt_acc_b + sg.seg_len, butt_step_b);
                }

                const alcove_step: f32 = 19.0;
                var sa_pos: f32 = alcove_step - alcove_acc_b;
                while (sa_pos <= sg.seg_len) : (sa_pos += alcove_step) {
                    const fr = sa_pos / sg.seg_len;
                    const ha_r = hash1(@as(f32, @floatFromInt(sg.bay_id)) * 2.7, sg.mid.y * 0.17, cfg.seed + 89);
                    if (ha_r > 0.36) {
                        const fy = fa + (fb - fa) * fr;
                        const inner_face = (ha_r > 0.64) or sg.near_bastion;
                        const p_alc = if (inner_face) a_in.lerp(b_in, fr) else a_out.lerp(b_out, fr);
                        try emitUtilityAlcove(m, p_alc, fy, sg.h, sg.yaw, inner_face);
                    }
                }
                alcove_acc_b = @mod(alcove_acc_b + sg.seg_len, alcove_step);

                const conduit_on = hash1(@as(f32, @floatFromInt(sg.bay_id / 2)) * 3.3, 4.1, cfg.seed + 137) > 0.44;
                if (conduit_on and sg.h > 1.85) {
                    const pipe_off: f32 = -0.14;
                    const pa_c = Vec2.init(a_in.x + sg.n_out.x * pipe_off, a_in.y + sg.n_out.y * pipe_off);
                    const pb_c = Vec2.init(b_in.x + sg.n_out.x * pipe_off, b_in.y + sg.n_out.y * pipe_off);
                    try addTube4(m, chunker.simToWorld(pa_c, fa + 0.62), chunker.simToWorld(pb_c, fb + 0.62), 0.072, s_pipe_sec);
                    try ops.addBeam(
                        m,
                        chunker.simToWorld(pa_c, fa + 0.94),
                        chunker.simToWorld(pb_c, fb + 0.94),
                        0.11,
                        0.08,
                        Vec3.init(0, 1, 0),
                        s_tech,
                    );
                    const cl_step: f32 = 3.8;
                    var sc: f32 = cl_step - clamp_acc_b;
                    while (sc <= sg.seg_len) : (sc += cl_step) {
                        const fr = sc / sg.seg_len;
                        const fy = fa + (fb - fa) * fr;
                        const p_cl = a_in.lerp(b_in, fr);
                        const vs = m.verts.items.len;
                        try addBox5(m, Vec3.init(0, 0.78, 0.11), Vec3.init(0.06, 0.24, 0.11), s_steel, s_steel);
                        m.transformRange(vs, chunker.simToWorld(p_cl, fy), sg.yaw);
                    }
                    clamp_acc_b = @mod(clamp_acc_b + sg.seg_len, cl_step);
                }
            } else {
                butt_acc_b = 2.0;
                joint_acc_b = 1.6;
            }
        }
        u_acc += du;
        u_top_acc += du_top;
    }

    try emitBaseFortressPiers(m, prof_s, prof_n, prof_w, prof_e, cfg);

    try emitSciFiBumpModules(m, .south, prof_s, cfg);
    try emitSciFiBumpModules(m, .north, prof_n, cfg);
    try emitSciFiBumpModules(m, .west, prof_w, cfg);
    try emitSciFiBumpModules(m, .east, prof_e, cfg);

    for (breach_defs, 0..) |bd, bi| {
        const bf = resolveBreachFrame(bd, snaps[bi], cfg);
        const seed = cfg.seed +% bd.seed_off;
        switch (bd.kind) {
            .pipe_trench => try buildMassivePipeTrenchBreach(m, bf, seed, bi == 1),
            .west_culvert => try buildWestCurvedCulvertBreach(m, bf, seed),
            .jagged_rebar => try buildJaggedRebarBreach(m, bf, seed),
            .east_slab_collapse => try buildEastSlabCollapseBreach(m, bf, seed, bi == 5),
            .parapet_v => try buildParapetVBreach(m, bf, seed, bi == 7),
            .clean_break => try buildCleanBreakBreach(m, bf, seed),
        }
    }
}

fn scanSideProfile(side: WallSide) SideProfile {
    var edge: [149]f32 = @splat(0.0);
    for (0..149) |si| {
        const s: f32 = @floatFromInt(si);
        edge[si] = switch (side) {
            .south => blk: {
                var y: f32 = 0.5;
                while (y < 36.0) : (y += 0.25) {
                    if (T.wall(.{ .x = s, .y = y }) > 0.0) break :blk y;
                }
                break :blk 12.0;
            },
            .north => blk: {
                var y: f32 = T.size - 0.5;
                while (y > T.size - 36.0) : (y -= 0.25) {
                    if (T.wall(.{ .x = s, .y = y }) > 0.0) break :blk y;
                }
                break :blk T.size - 12.0;
            },
            .west => blk: {
                var x: f32 = 0.5;
                while (x < 36.0) : (x += 0.25) {
                    if (T.wall(.{ .x = x, .y = s }) > 0.0) break :blk x;
                }
                break :blk 12.0;
            },
            .east => blk: {
                var x: f32 = T.size - 0.5;
                while (x > T.size - 36.0) : (x -= 0.25) {
                    if (T.wall(.{ .x = x, .y = s }) > 0.0) break :blk x;
                }
                break :blk T.size - 12.0;
            },
        };
    }

    const is_low = (side == .south or side == .west);
    if (is_low) {
        var b_min: f32 = 20.0;
        for (16..45) |si| b_min = @min(b_min, edge[si]);
        const base_c = std.math.clamp(b_min - 0.34, 3.8, 6.2);

        var l_min: f32 = 20.0;
        for (50..108) |si| l_min = @min(l_min, edge[si]);
        const lane_c = std.math.clamp(l_min - 0.30, base_c + 1.5, 8.2);

        var c_min: f32 = 20.0;
        for (115..127) |si| c_min = @min(c_min, edge[si]);
        const corn_c = std.math.clamp(c_min - 0.30, lane_c + 1.8, 11.2);

        var step_base: f32 = 47.0;
        for (41..55) |si| {
            if (edge[si] >= base_c + 1.45) {
                step_base = @as(f32, @floatFromInt(si)) - 0.5;
                break;
            }
        }
        var step_corn: f32 = 115.0;
        for (108..122) |si| {
            if (edge[si] >= lane_c + 1.85) {
                step_corn = @as(f32, @floatFromInt(si)) - 0.5;
                break;
            }
        }
        return .{ .edge = edge, .base_c = base_c, .lane_c = lane_c, .corn_c = corn_c, .step_base = step_base, .step_corn = step_corn };
    } else {
        var b_max: f32 = T.size - 20.0;
        for (104..133) |si| b_max = @max(b_max, edge[si]);
        const base_c = std.math.clamp(b_max + 0.34, T.size - 6.2, T.size - 3.8);

        var l_max: f32 = T.size - 20.0;
        for (40..99) |si| l_max = @max(l_max, edge[si]);
        const lane_c = std.math.clamp(l_max + 0.30, T.size - 8.2, base_c - 1.5);

        var c_max: f32 = T.size - 20.0;
        for (21..34) |si| c_max = @max(c_max, edge[si]);
        const corn_c = std.math.clamp(c_max + 0.30, T.size - 11.2, lane_c - 1.8);

        var step_base: f32 = 101.0;
        var si: usize = 107;
        while (si >= 93) : (si -= 1) {
            if (edge[si] <= base_c - 1.45) {
                step_base = @as(f32, @floatFromInt(si)) + 0.5;
                break;
            }
        }
        var step_corn: f32 = 33.0;
        var ci: usize = 40;
        while (ci >= 26) : (ci -= 1) {
            if (edge[ci] <= lane_c - 1.85) {
                step_corn = @as(f32, @floatFromInt(ci)) + 0.5;
                break;
            }
        }
        return .{ .edge = edge, .base_c = base_c, .lane_c = lane_c, .corn_c = corn_c, .step_base = step_base, .step_corn = step_corn };
    }
}

fn buildRectilinearCornerPoints(
    gpa: std.mem.Allocator,
    out: *std.ArrayList(Vec2),
    ps: SideProfile,
    pn: SideProfile,
    pw: SideProfile,
    pe: SideProfile,
) !void {
    const corners = [_]Vec2{
        .{ .x = 6.2, .y = 6.2 },
        .{ .x = pw.base_c, .y = 11.5 },
        .{ .x = pw.base_c, .y = pw.step_base },
        .{ .x = pw.lane_c, .y = pw.step_base },
        .{ .x = pw.lane_c, .y = pw.step_corn },
        .{ .x = pw.corn_c, .y = pw.step_corn },
        .{ .x = pw.corn_c, .y = 127.0 },
        .{ .x = 21.0, .y = pn.corn_c },
        .{ .x = pn.step_corn, .y = pn.corn_c },
        .{ .x = pn.step_corn, .y = pn.lane_c },
        .{ .x = pn.step_base, .y = pn.lane_c },
        .{ .x = pn.step_base, .y = pn.base_c },
        .{ .x = 136.5, .y = pn.base_c },
        .{ .x = 141.8, .y = 141.8 },
        .{ .x = pe.base_c, .y = 136.5 },
        .{ .x = pe.base_c, .y = pe.step_base },
        .{ .x = pe.lane_c, .y = pe.step_base },
        .{ .x = pe.lane_c, .y = pe.step_corn },
        .{ .x = pe.corn_c, .y = pe.step_corn },
        .{ .x = pe.corn_c, .y = 21.0 },
        .{ .x = 127.0, .y = ps.corn_c },
        .{ .x = ps.step_corn, .y = ps.corn_c },
        .{ .x = ps.step_corn, .y = ps.lane_c },
        .{ .x = ps.step_base, .y = ps.lane_c },
        .{ .x = ps.step_base, .y = ps.base_c },
        .{ .x = 11.5, .y = ps.base_c },
    };
    try out.appendSlice(gpa, &corners);
}

fn wallCoordAt(side: WallSide, prof: SideProfile, s: f32) f32 {
    return switch (side) {
        .south, .west => if (s < prof.step_base) prof.base_c else if (s < prof.step_corn) prof.lane_c else prof.corn_c,
        .north, .east => if (s > prof.step_base) prof.base_c else if (s > prof.step_corn) prof.lane_c else prof.corn_c,
    };
}

fn sideFrame(side: WallSide, s: f32, c: f32) struct { pos: Vec2, yaw: f32, out: Vec2 } {
    return switch (side) {
        .south => .{ .pos = .{ .x = s, .y = c }, .yaw = std.math.pi, .out = .{ .x = 0, .y = -1 } },
        .north => .{ .pos = .{ .x = s, .y = c }, .yaw = 0.0, .out = .{ .x = 0, .y = 1 } },
        .west => .{ .pos = .{ .x = c, .y = s }, .yaw = std.math.pi * 0.5, .out = .{ .x = -1, .y = 0 } },
        .east => .{ .pos = .{ .x = c, .y = s }, .yaw = -std.math.pi * 0.5, .out = .{ .x = 1, .y = 0 } },
    };
}

fn emitBaseFortressPiers(
    m: *CadMesh,
    ps: SideProfile,
    pn: SideProfile,
    pw: SideProfile,
    pe: SideProfile,
    cfg: params.MapArch,
) !void {
    const wt = cfg.outer_wall_thick;
    const base_h = 2.68 * std.math.clamp(cfg.outer_wall_h / 2.45, 0.88, 1.15);

    const PierSpec = struct { side: WallSide, prof: SideProfile, spots: [3]f32, is_red: bool };
    const specs = [4]PierSpec{
        .{ .side = .south, .prof = ps, .spots = .{ 19.5, 31.5, 43.0 }, .is_red = false },
        .{ .side = .west, .prof = pw, .spots = .{ 19.5, 31.5, 43.0 }, .is_red = false },
        .{ .side = .north, .prof = pn, .spots = .{ 105.0, 116.0, 128.0 }, .is_red = true },
        .{ .side = .east, .prof = pe, .spots = .{ 105.0, 116.0, 128.0 }, .is_red = true },
    };

    for (specs) |sp| {
        for (sp.spots, 0..) |s_pos, pi| {
            const c_in = sp.prof.base_c;
            const fr = sideFrame(sp.side, s_pos, c_in);
            const p_out = fr.pos.add(fr.out.mul(wt));
            var clash = false;
            for (cupola_spots) |cp| {
                if (p_out.dist(cp) < 4.5) clash = true;
            }
            if (clash) continue;

            const fy = T.floor(fr.pos);
            const f_ext = @min(fy, T.floor(fr.pos.add(fr.out.mul(wt + 2.8))));
            const bot_rel = (f_ext - fy) - 1.55;
            const pier_h = base_h + (if (pi == 1) @as(f32, 0.42) else @as(f32, 0.30));
            const half_w: f32 = if (pi == 1) 1.85 else 1.65;
            const proj: f32 = if (pi == 1) 2.65 else 2.35;

            const vs = m.verts.items.len;
            try addChamferCapBox(
                m,
                Vec3.init(0, (bot_rel + 0.72) * 0.5, -wt * 0.5 - proj * 0.52),
                Vec3.init(half_w + 0.38, (0.72 - bot_rel) * 0.5, (wt + proj) * 0.52 + 0.32),
                0.06,
                s_base_plinth,
                s_base_curb,
            );
            const neck_lo = pier_h - 0.62;
            const neck_hi = pier_h - 0.26;
            try addChamferCapBox(
                m,
                Vec3.init(0, (0.65 + neck_lo) * 0.5, -wt * 0.5 - proj * 0.5),
                Vec3.init(half_w, (neck_lo - 0.65) * 0.5 + 0.05, (wt + proj) * 0.5),
                0.04,
                s_base_wall,
                s_base_wall,
            );
            try addBox5(
                m,
                Vec3.init(0, (neck_lo + neck_hi) * 0.5, -wt * 0.5 - proj * 0.5),
                Vec3.init(half_w - 0.14, (neck_hi - neck_lo) * 0.5 + 0.02, (wt + proj) * 0.5 - 0.12),
                s_flute,
                s_tech,
            );
            try addChamferCapBox(
                m,
                Vec3.init(0, (neck_hi + pier_h) * 0.5, -wt * 0.5 - proj * 0.5),
                Vec3.init(half_w + 0.12, (pier_h - neck_hi) * 0.5, (wt + proj) * 0.5 + 0.12),
                0.05,
                s_base_curb,
                s_wall_top,
            );
            const slot_s = if (sp.is_red) s_red_slot else s_blue_slot;
            try addBox5(m, Vec3.init(0, pier_h * 0.52, 0.015), Vec3.init(0.11, 0.54, 0.022), s_tech, s_tech);
            try addBox5(m, Vec3.init(0, pier_h * 0.52, 0.036), Vec3.init(0.036, 0.42, 0.012), slot_s, slot_s);
            m.transformRange(vs, chunker.simToWorld(fr.pos, fy), fr.yaw);
        }
    }

    const step_corners = [4]struct { side: WallSide, s: f32, c_lo: f32, c_hi: f32 }{
        .{ .side = .south, .s = ps.step_base, .c_lo = ps.base_c, .c_hi = ps.lane_c },
        .{ .side = .west, .s = pw.step_base, .c_lo = pw.base_c, .c_hi = pw.lane_c },
        .{ .side = .north, .s = pn.step_base, .c_lo = pn.lane_c, .c_hi = pn.base_c },
        .{ .side = .east, .s = pe.step_base, .c_lo = pe.lane_c, .c_hi = pe.base_c },
    };
    for (step_corners) |sc| {
        const c_mid = (sc.c_lo + sc.c_hi) * 0.5;
        const fr = sideFrame(sc.side, sc.s, c_mid);
        const fy = T.floor(fr.pos);
        const vs = m.verts.items.len;
        const h_step = base_h + 0.24;
        try addChamferCapBox(
            m,
            Vec3.init(0, h_step * 0.5 - 0.55, -wt * 0.50),
            Vec3.init(1.48, h_step * 0.5 + 0.55, @abs(sc.c_hi - sc.c_lo) * 0.5 + wt * 0.68),
            0.06,
            s_base_wall,
            s_wall_top,
        );
        m.transformRange(vs, chunker.simToWorld(fr.pos, fy), fr.yaw);
        const solar_p = fr.pos.add(fr.out.mul(wt * 0.50));
        try aerospace.addSolarPanelUnit(m, chunker.simToWorld(solar_p, fy + h_step), aerospace.sun_panel_yaw, 2.25, 1.35, 0.58, 0.48, false);
    }
}

fn emitSciFiBumpModules(m: *CadMesh, side: WallSide, prof: SideProfile, cfg: params.MapArch) !void {
    const is_low = (side == .south or side == .west);
    const is_red_side = (side == .north or side == .east);
    var s_idx: usize = 16;
    while (s_idx <= 132) {
        const sf: f32 = @floatFromInt(s_idx);
        const wc = wallCoordAt(side, prof, sf);
        const dep = if (is_low) prof.edge[s_idx] - wc else wc - prof.edge[s_idx];

        if (dep < 0.40 or bumpBlocked(side, sf, wc)) {
            s_idx += 1;
            continue;
        }

        const s0 = s_idx;
        var s1 = s_idx;
        var min_dep = dep;
        var sum_dep: f32 = dep;
        var cnt: f32 = 1.0;
        while (s1 + 1 <= 132) {
            const ns = s1 + 1;
            const nsf: f32 = @floatFromInt(ns);
            const nwc = wallCoordAt(side, prof, nsf);
            if (@abs(nwc - wc) > 0.15) break;
            if (bumpBlocked(side, nsf, nwc)) break;
            const nd = if (is_low) prof.edge[ns] - nwc else nwc - prof.edge[ns];
            if (nd < 0.42) break;
            s1 = ns;
            min_dep = @min(min_dep, nd);
            sum_dep += nd;
            cnt += 1.0;
        }
        s_idx = s1 + 1;

        const run_len = @as(f32, @floatFromInt(s1 - s0 + 1));
        if (run_len < 2.0) continue;
        const n_bays: usize = @max(1, @as(usize, @intFromFloat(@ceil(run_len / 5.4))));
        const bay_stride = run_len / @as(f32, @floatFromInt(n_bays));
        const avg_dep = sum_dep / cnt;
        const safe_dep = std.math.clamp(@min(min_dep + 0.35, avg_dep) - 0.16, 0.52, 2.85);

        for (0..n_bays) |bi| {
            const bs_mid = @as(f32, @floatFromInt(s0)) + (@as(f32, @floatFromInt(bi)) + 0.5) * bay_stride;
            const bay_w = std.math.clamp(bay_stride - 0.65, 1.85, 4.95);
            const fr = sideFrame(side, bs_mid, wc);
            const fy = T.floor(fr.pos.sub(fr.out.mul(safe_dep * 0.5)));
            const pick_u: u32 = @intFromFloat(@floor(hash1(bs_mid * 0.37, wc * 0.29, cfg.seed +% @as(u32, @intFromEnum(side)) * 71) * 6.0));
            const kind_i = pick_u % 6;
            if (kind_i == 4 or kind_i == 5) {
                try aerospace.addWallSolarBay(m, fr.pos, fy, fr.yaw, bay_w, safe_dep, is_red_side);
            } else {
                try emitSciFiModule(m, fr.pos, fy, fr.yaw, bay_w, safe_dep, kind_i, is_red_side);
            }
        }
    }
}

fn bumpBlocked(side: WallSide, s: f32, wc: f32) bool {
    const fr = sideFrame(side, s, wc);
    const p = fr.pos;
    if (p.dist(overpass_nw) < 10.5 or p.dist(overpass_se) < 10.5) return true;
    const blue_fnt = map.fountain.mul(1.0 / map.unit_per_m);
    const red_fnt = map.turned(map.fountain).mul(1.0 / map.unit_per_m);
    if (p.dist(blue_fnt) < 14.5 or p.dist(red_fnt) < 15.5) return true;
    for (breach_defs) |bd| {
        if (bd.side == side and @abs(s - bd.center_coord) < bd.half_span + 1.2) return true;
    }
    return false;
}

fn emitSciFiModule(
    m: *CadMesh,
    wall_pos: Vec2,
    fy: f32,
    yaw: f32,
    width: f32,
    depth: f32,
    kind: u32,
    is_red: bool,
) !void {
    const vs = m.verts.items.len;
    const hx = width * 0.5;
    const hz = depth * 0.5;
    const zc = hz - 0.12;
    const slot_s = if (is_red) s_red_slot else s_blue_slot;

    try addChamferCapBox(m, Vec3.init(0, -0.10, zc), Vec3.init(hx, 0.28, hz + 0.12), 0.04, s_base_plinth, s_wall_top);

    switch (kind) {
        0 => {
            const r_t = std.math.clamp(depth * 0.24, 0.22, 0.44);
            const z_front = @max(r_t + 0.14, depth - r_t - 0.16);
            const y_lo = 0.26 + r_t;
            const y_hi = y_lo + r_t * 2.05;
            for ([_]f32{ -hx * 0.58, hx * 0.58 }) |sx| {
                try addChamferCapBox(m, Vec3.init(sx, y_lo * 0.5 + 0.05, z_front * 0.55), Vec3.init(0.24, y_lo * 0.5 + 0.05, z_front * 0.52 + 0.12), 0.03, s_ind_dark, s_base_curb);
            }
            try addFlangedPipe(8, m, &.{ Vec3.init(-hx + 0.14, y_lo, z_front), Vec3.init(hx - 0.14, y_lo, z_front) }, r_t, 1, s_pipe_hero, s_flange_lt);
            if (depth >= 0.85) {
                try addFlangedPipe(6, m, &.{ Vec3.init(-hx + 0.22, y_hi, z_front * 0.55), Vec3.init(hx - 0.22, y_hi, z_front * 0.55) }, r_t * 0.76, 1, s_pipe_sec, s_steel);
            }
            for ([_]f32{ -hx * 0.42, hx * 0.42 }) |sx| {
                try addTube4(m, Vec3.init(sx, y_lo, z_front), Vec3.init(sx, y_lo + 0.28, -0.24), r_t * 0.36, s_steel);
            }
        },
        1 => {
            const rad_h = std.math.clamp(1.15 + depth * 0.36, 1.25, 2.05);
            try addChamferCapBox(m, Vec3.init(-hx + 0.16, rad_h * 0.5 + 0.12, zc), Vec3.init(0.16, rad_h * 0.5, hz + 0.08), 0.03, s_ind_wall, s_wall_top);
            try addChamferCapBox(m, Vec3.init(hx - 0.16, rad_h * 0.5 + 0.12, zc), Vec3.init(0.16, rad_h * 0.5, hz + 0.08), 0.03, s_ind_wall, s_wall_top);
            try addChamferCapBox(m, Vec3.init(0, rad_h + 0.14, zc), Vec3.init(hx, 0.11, hz + 0.10), 0.03, s_base_curb, s_wall_top);
            try addBox5(m, Vec3.init(0, rad_h * 0.5 + 0.14, zc * 0.65), Vec3.init(hx - 0.30, rad_h * 0.44, hz * 0.65), s_tech, s_tech);
            const n_fins: usize = @max(4, @min(9, @as(usize, @intFromFloat(width * 1.8))));
            for (0..n_fins) |fi| {
                const frac = (@as(f32, @floatFromInt(fi)) + 0.5) / @as(f32, @floatFromInt(n_fins)) - 0.5;
                const fx = frac * (width - 0.72);
                try addBox5(m, Vec3.init(fx, rad_h * 0.52 + 0.12, zc + hz * 0.18), Vec3.init(0.055, rad_h * 0.42, hz * 0.72), s_flute, s_steel);
            }
            try addBox5(m, Vec3.init(hx - 0.16, rad_h * 0.66, depth - 0.02), Vec3.init(0.025, 0.24, 0.015), slot_s, slot_s);
        },
        2 => {
            const pod_h = std.math.clamp(1.25 + depth * 0.32, 1.35, 2.08);
            try addChamferCapBox(m, Vec3.init(0, pod_h * 0.5 + 0.14, zc), Vec3.init(hx * 0.88, pod_h * 0.5, hz * 0.88 + 0.10), 0.05, s_ind_wall, s_wall_top);
            try addBox5(m, Vec3.init(-hx * 0.12, pod_h * 0.54 + 0.14, depth - 0.12), Vec3.init(hx * 0.56, pod_h * 0.34, 0.08), s_tech, s_tech);
            for (0..3) |ri| {
                const ry = 0.42 + @as(f32, @floatFromInt(ri)) * (pod_h * 0.24);
                try addBox5(m, Vec3.init(-hx * 0.12, ry, depth - 0.05), Vec3.init(hx * 0.48, 0.036, 0.04), s_steel, s_steel);
            }
            try addBox5(m, Vec3.init(hx * 0.60, pod_h * 0.64 + 0.12, depth - 0.05), Vec3.init(0.03, 0.26, 0.015), slot_s, slot_s);
            for (0..3) |ci| {
                const cx = (@as(f32, @floatFromInt(ci)) - 1.0) * (hx * 0.44);
                try addCable4(m, Vec3.init(cx, pod_h + 0.12, zc + hz * 0.25), Vec3.init(cx, pod_h + 0.36, -0.22), -0.18, Vec3.init(0, 0, 0), 0.048, 5, s_cable);
            }
        },
        3 => {
            const pad_h: f32 = 0.58;
            try addChamferCapBox(m, Vec3.init(0, pad_h * 0.5 + 0.12, zc), Vec3.init(hx * 0.92, pad_h * 0.5, hz * 0.92 + 0.10), 0.04, s_base_wall, s_wall_top);
            try addChamferCapBox(m, Vec3.init(-hx * 0.50, pad_h + 0.56, zc * 0.72), Vec3.init(hx * 0.34, 0.48, hz * 0.64), 0.035, s_ind_dark, s_steel);
            try addBox5(m, Vec3.init(-hx * 0.50, pad_h + 0.68, zc * 0.72 + hz * 0.64), Vec3.init(0.03, 0.22, 0.014), slot_s, slot_s);
            const ax = hx * 0.28;
            const az = zc + hz * 0.10;
            try ops.addBeam(m, Vec3.init(ax - 0.28, pad_h + 0.08, az - 0.12), Vec3.init(ax - 0.28, pad_h + 1.08, az - 0.05), 0.07, 0.07, Vec3.init(0, 0, 1), s_steel);
            try ops.addBeam(m, Vec3.init(ax + 0.28, pad_h + 0.08, az - 0.12), Vec3.init(ax + 0.28, pad_h + 1.08, az - 0.05), 0.07, 0.07, Vec3.init(0, 0, 1), s_steel);
            const vs_arr = m.verts.items.len;
            const arr_w = @min(0.74, hx * 0.48);
            const arr_h = @min(0.62, depth * 0.42 + 0.22);
            try addChamferCapBox(m, Vec3.init(0, 0, 0), Vec3.init(arr_w, arr_h, 0.08), 0.025, s_steel, s_steel);
            try addBox5(m, Vec3.init(0, 0, 0.075), Vec3.init(arr_w * 0.86, arr_h * 0.84, 0.03), s_tech, s_tech);
            transformRange3D(m, vs_arr, Vec3.init(ax, pad_h + 1.18, az), 0.0, -0.44, 0.0);
        },
        else => {
            const bay_h = std.math.clamp(1.18 + depth * 0.26, 1.24, 1.88);
            try addChamferCapBox(m, Vec3.init(0, bay_h * 0.5 + 0.14, zc), Vec3.init(hx * 0.90, bay_h * 0.5, hz * 0.86 + 0.10), 0.04, s_ind_dark, s_ind_top);
            const n_ribs: usize = @max(3, @min(7, @as(usize, @intFromFloat(width * 1.4))));
            for (0..n_ribs) |ri| {
                const frac = (@as(f32, @floatFromInt(ri)) + 0.5) / @as(f32, @floatFromInt(n_ribs)) - 0.5;
                try addBox5(m, Vec3.init(frac * (width * 0.78), bay_h * 0.52 + 0.14, depth - 0.12), Vec3.init(0.07, bay_h * 0.44, 0.08), s_steel, s_steel);
            }
            try addChamferCapBox(m, Vec3.init(-hx * 0.35, bay_h + 0.28, zc), Vec3.init(hx * 0.28, 0.16, hz * 0.52), 0.03, s_tech, s_steel);
            try addChamferCapBox(m, Vec3.init(hx * 0.35, bay_h + 0.24, zc), Vec3.init(hx * 0.24, 0.12, hz * 0.48), 0.025, s_base_curb, s_wall_top);
        },
    }

    m.transformRange(vs, chunker.simToWorld(wall_pos, fy), yaw);
}

fn buildCleanBreakBreach(m: *CadMesh, bf: BreachFrame, seed: u32) !void {
    const wh = bf.wall_h;
    const hg = bf.half_gap;
    const s_wall_end = @max(2.4, hg - 0.55);
    const w_tan = bf.wTan();
    const w_out = bf.wOut();

    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const s_sh = sd * s_wall_end;
        const fy = bf.floorAt(s_sh, 0.0);
        const vs = m.verts.items.len;
        try addChamferCapBox(m, Vec3.init(0, wh * 0.46 - 0.30, 0), Vec3.init(0.74, wh * 0.46 + 0.30, bf.wall_thick * 0.54), 0.05, s_ind_wall, s_ind_top);
        try addChamferCapBox(m, Vec3.init(-sd * 0.64, wh * 0.25 - 0.15, -0.10), Vec3.init(0.52, wh * 0.25 + 0.15, bf.wall_thick * 0.40), 0.04, s_ind_dark, s_ind_dark);
        m.transformRange(vs, bf.worldAt(s_sh, 0.0, fy), bf.yaw + sd * 0.04);

        try addShoulderTalusWedge(m, bf, s_sh - sd * 0.45, 0.30, sd, 1.15, 0.48, 1.55, s_ind_dark);
        try addWeldedRebarGrid(m, bf.worldAt(s_sh - sd * 0.52, 0.05, fy + wh * 0.62), w_tan.mul(-sd), w_out, 1.35, 0.96, seed +% @as(u32, if (sd > 0) 71 else 97));
    }

    try ops.addIBeam(m, bf.worldAt(-s_wall_end - 0.1, 0.12, bf.floor_a + 1.72), bf.worldAt(-0.9, 0.38, bf.floor_a + 1.44), 0.20, 0.26, 0.040, Vec3.init(0, 1, 0), s_steel);
    try ops.addIBeam(m, bf.worldAt(s_wall_end + 0.1, -0.10, bf.floor_b + 1.65), bf.worldAt(1.0, 0.28, bf.floor_b + 1.48), 0.18, 0.24, 0.038, Vec3.init(0, 1, 0), s_steel);

    for (0..3) |ci| {
        const fc = @as(f32, @floatFromInt(ci)) - 1.0;
        const h1 = hash1(@as(f32, @floatFromInt(ci)) * 3.1, 2.3, seed + 131);
        const p0 = bf.worldAt(-(s_wall_end - 0.25), 0.12 + fc * 0.24, bf.floor_a + 1.64 + fc * 0.09);
        const p1 = bf.worldAt((s_wall_end - 0.25), 0.20 + fc * 0.22, bf.floor_b + 1.56 - fc * 0.08);
        try addCable4(m, p0, p1, 0.62 + 0.35 * h1, w_out.mul(0.24 + 0.20 * h1), 0.046, 6, s_cable);
    }

    try addTiltedSlab(m, bf.simAt(0.3, 1.35), 1.30, 0.30, 0.92, bf.yaw + 0.24, 0.26, -0.12, seed + 167, true);
    try addAngularRubbleSlope(m, bf.simAt(0.0, 1.05), bf.tan, bf.out, 2.4, 0.95, 6, seed + 199);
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
    return switch (side) {
        .south, .north => p.x,
        .west, .east => p.y,
    };
}

fn computeSteppedHeight(
    mid: Vec2,
    zone_a: bool,
    breach_id: ?u8,
    near_overpass: bool,
    d_ov: f32,
    bay_id: u32,
    cfg: params.MapArch,
) f32 {
    if (zone_a) {
        const tiers_a = [4]f32{ 2.60, 2.75, 2.85, 2.55 };
        const pick = @as(usize, @intFromFloat(@floor(hash1(@as(f32, @floatFromInt(bay_id)) * 1.7, 3.1, cfg.seed + 5) * 4.0))) & 3;
        const base_scale = cfg.outer_wall_h / 2.45;
        return tiers_a[pick] * std.math.clamp(base_scale, 0.88, 1.15);
    }

    if (near_overpass) {
        if (d_ov < 7.6) return 2.25;
        if (d_ov >= 8.7 and d_ov <= 10.9) return 0.56;
        return 2.05;
    }

    const tiers_b = [6]f32{ 1.98, 2.24, 2.52, 2.78, 2.38, 2.10 };
    const bay_pick = @as(usize, @intFromFloat(@floor(hash1(@as(f32, @floatFromInt(bay_id)) * 2.3, 7.9, cfg.seed + 19) * 6.0))) % tiers_b.len;
    const h = tiers_b[bay_pick] * std.math.clamp(cfg.outer_wall_h / 2.45, 0.88, 1.14);

    if (breach_id) |bid| {
        const bd = breach_defs[bid];
        const dist = @abs(sideCoord(mid, bd.side) - bd.center_coord);
        const jagged = (hash1(mid.x * 0.43, mid.y * 0.43, cfg.seed +% bd.seed_off) - 0.5) * 0.20;
        if (dist <= bd.core_half * 0.72) {
            return @max(0.24, bd.sill_h + jagged * 0.55);
        } else if (dist <= bd.core_half) {
            return @max(0.42, bd.sill_h + 0.38 + jagged);
        } else {
            const t = std.math.clamp((dist - bd.core_half) / @max(bd.half_span - bd.core_half, 0.5), 0.0, 1.0);
            const tier_h = if (t < 0.46) bd.sill_h + (h - bd.sill_h) * 0.48 else bd.sill_h + (h - bd.sill_h) * 0.80;
            return std.math.clamp(tier_h + jagged, bd.sill_h + 0.30, h);
        }
    }

    return h;
}

fn resolveBreachFrame(bd: BreachDef, sn: BreachSnap, cfg: params.MapArch) BreachFrame {
    const center = if (sn.mid_dist < 4.5)
        sn.mid_c
    else if (sn.count > 0.5)
        sn.sum_c.mul(1.0 / sn.count)
    else
        bd.nom_pos;

    var out = if (sn.count > 0.5) sn.sum_out.norm() else bd.nom_out.norm();
    if (out.dot(bd.nom_out) < 0.35) out = bd.nom_out.norm();

    var tan = if (sn.sh_a_dist < 3.5 and sn.sh_b_dist < 3.5 and sn.sh_a.dist(sn.sh_b) > 2.5)
        sn.sh_b.sub(sn.sh_a).norm()
    else if (sn.count > 0.5)
        sn.sum_tan.norm()
    else
        Vec2.init(out.y, -out.x);

    tan = tan.sub(out.mul(tan.dot(out))).norm();
    const left_n = Vec2.init(-tan.y, tan.x);
    if (left_n.dot(out) < 0.0) tan = tan.mul(-1.0);

    const half_gap = if (sn.sh_a_dist < 3.5 and sn.sh_b_dist < 3.5)
        std.math.clamp(sn.sh_a.dist(sn.sh_b) * 0.5, bd.core_half * 0.80, bd.half_span * 0.96)
    else
        bd.core_half + 0.70;

    const p_a = center.sub(tan.mul(half_gap));
    const p_b = center.add(tan.mul(half_gap));
    return .{
        .center = center,
        .tan = tan,
        .out = out,
        .yaw = std.math.atan2(tan.y, tan.x),
        .half_gap = half_gap,
        .floor_c = T.floor(center),
        .floor_a = T.floor(p_a),
        .floor_b = T.floor(p_b),
        .wall_h = cfg.outer_wall_h,
        .wall_thick = cfg.outer_wall_thick,
        .sill_h = bd.sill_h,
    };
}

fn emitSegmentBulkheads(
    m: *CadMesh,
    a_in: Vec2,
    b_in: Vec2,
    a_out: Vec2,
    b_out: Vec2,
    a_pl: Vec2,
    b_pl: Vec2,
    fa: f32,
    fb: f32,
    pl_bot_a: f32,
    pl_bot_b: f32,
    sg: SegInfo,
    prev_sg: SegInfo,
    next_sg: SegInfo,
    wall_cap_s: Surf,
    plinth_s: Surf,
) !void {
    if (!prev_sg.active) {
        try m.addQuad(
            chunker.simToWorld(a_out, pl_bot_a),
            chunker.simToWorld(a_in, fa - 0.80),
            chunker.simToWorld(a_in, fa + sg.h),
            chunker.simToWorld(a_out, fa + sg.h),
            wall_cap_s,
        );
        try m.addQuad(
            chunker.simToWorld(a_pl, pl_bot_a),
            chunker.simToWorld(a_out, pl_bot_a),
            chunker.simToWorld(a_out, fa + sg.plinth_h + 0.04),
            chunker.simToWorld(a_pl, fa + sg.plinth_h),
            plinth_s,
        );
    } else if (sg.h > prev_sg.h + 0.04) {
        const y_lo = fa + prev_sg.h - 0.03;
        const y_hi = fa + sg.h;
        try m.addQuad(
            chunker.simToWorld(a_out, y_lo),
            chunker.simToWorld(a_in, y_lo),
            chunker.simToWorld(a_in, y_hi),
            chunker.simToWorld(a_out, y_hi),
            wall_cap_s,
        );
    }
    if (prev_sg.active and sg.plinth_h > prev_sg.plinth_h + 0.04) {
        try m.addQuad(
            chunker.simToWorld(a_pl, fa + prev_sg.plinth_h - 0.02),
            chunker.simToWorld(a_out, fa + prev_sg.plinth_h - 0.02),
            chunker.simToWorld(a_out, fa + sg.plinth_h + 0.04),
            chunker.simToWorld(a_pl, fa + sg.plinth_h),
            plinth_s,
        );
    }

    if (!next_sg.active) {
        try m.addQuad(
            chunker.simToWorld(b_in, fb - 0.80),
            chunker.simToWorld(b_out, pl_bot_b),
            chunker.simToWorld(b_out, fb + sg.h),
            chunker.simToWorld(b_in, fb + sg.h),
            wall_cap_s,
        );
        try m.addQuad(
            chunker.simToWorld(b_out, pl_bot_b),
            chunker.simToWorld(b_pl, pl_bot_b),
            chunker.simToWorld(b_pl, fb + sg.plinth_h),
            chunker.simToWorld(b_out, fb + sg.plinth_h + 0.04),
            plinth_s,
        );
    } else if (sg.h > next_sg.h + 0.04) {
        const y_lo = fb + next_sg.h - 0.03;
        const y_hi = fb + sg.h;
        try m.addQuad(
            chunker.simToWorld(b_in, y_lo),
            chunker.simToWorld(b_out, y_lo),
            chunker.simToWorld(b_out, y_hi),
            chunker.simToWorld(b_in, y_hi),
            wall_cap_s,
        );
    }
    if (next_sg.active and sg.plinth_h > next_sg.plinth_h + 0.04) {
        try m.addQuad(
            chunker.simToWorld(b_out, fb + next_sg.plinth_h - 0.02),
            chunker.simToWorld(b_pl, fb + next_sg.plinth_h - 0.02),
            chunker.simToWorld(b_pl, fb + sg.plinth_h),
            chunker.simToWorld(b_out, fb + sg.plinth_h + 0.04),
            plinth_s,
        );
    }
}

fn emitPanelJointStrip(m: *CadMesh, p_in: Vec2, p_out: Vec2, y_in_bot: f32, y_top: f32, y_out_bot: f32, yaw: f32) !void {
    if (y_top <= y_in_bot + 0.25) return;
    {
        const h_in = (y_top - y_in_bot) * 0.5;
        const vs = m.verts.items.len;
        try addBox5(m, Vec3.init(0, y_in_bot + h_in, 0.004), Vec3.init(0.0225, h_in, 0.011), s_tech, s_tech);
        m.transformRange(vs, chunker.simToWorld(p_in, 0.0), yaw);
    }
    if (y_top > y_out_bot + 0.25) {
        const h_out = (y_top - y_out_bot) * 0.5;
        const vs = m.verts.items.len;
        try addBox5(m, Vec3.init(0, y_out_bot + h_out, -0.004), Vec3.init(0.0225, h_out, 0.011), s_tech, s_tech);
        m.transformRange(vs, chunker.simToWorld(p_out, 0.0), yaw);
    }
}

fn emitZoneAPilasterPair(
    m: *CadMesh,
    p_in: Vec2,
    p_out: Vec2,
    fy: f32,
    fm_y: f32,
    wall_h: f32,
    yaw: f32,
    is_red: bool,
    with_outer: bool,
) !void {
    {
        const vs = m.verts.items.len;
        const pil_h = wall_h - 0.28;
        try addChamferCapBox(m, Vec3.init(0, pil_h * 0.5 - 0.15, 0.11), Vec3.init(0.30, pil_h * 0.5 + 0.15, 0.15), 0.035, s_base_curb, s_base_curb);
        try addBox5(m, Vec3.init(0, pil_h * 0.58, 0.255), Vec3.init(0.065, 0.34, 0.025), s_tech, s_tech);
        const slot_s = if (is_red) s_red_slot else s_blue_slot;
        try addBox5(m, Vec3.init(0, pil_h * 0.58, 0.276), Vec3.init(0.026, 0.26, 0.012), slot_s, slot_s);
        try addBox5(m, Vec3.init(0, pil_h + 0.02, 0.12), Vec3.init(0.32, 0.045, 0.16), s_steel, s_steel);
        m.transformRange(vs, chunker.simToWorld(p_in, fy), yaw);
    }

    if (with_outer) {
        const vs = m.verts.items.len;
        const bot_rel = (fm_y - fy) - 1.35;
        const cap_top = wall_h - 0.04;
        try addChamferCapBox(
            m,
            Vec3.init(0, cap_top * 0.49, -0.34),
            Vec3.init(0.42, cap_top * 0.49, 0.38),
            0.05,
            s_base_wall,
            s_base_curb,
        );
        try addTrapezoidButtress(m, 0.36, bot_rel, wall_h * 0.48, -0.15, -0.96, -0.66, s_base_plinth, s_base_curb);
        try addBox5(m, Vec3.init(0, cap_top + 0.01, -0.35), Vec3.init(0.44, 0.04, 0.40), s_steel, s_steel);
        m.transformRange(vs, chunker.simToWorld(p_out, fy), yaw);
    }
}

fn emitIndustrialCounterfort(m: *CadMesh, p_out: Vec2, fy: f32, fm_y: f32, wall_h: f32, yaw: f32, seed: u32) !void {
    const h_var = 0.88 + 0.12 * hash1(p_out.x * 0.19, p_out.y * 0.19, seed);
    const butt_h = wall_h * @min(0.92, h_var);
    const bot_rel = (fm_y - fy) - 1.45;
    const vs = m.verts.items.len;

    try addTrapezoidButtress(m, 0.42, bot_rel, butt_h, 0.12, -1.15, -0.54, s_ind_wall, s_ind_cap);
    try addTrapezoidButtress(m, 0.50, bot_rel, 0.78, 0.08, -1.28, -1.04, s_ind_dark, s_ind_dark);
    try addBox5(m, Vec3.init(0, butt_h + 0.045, -0.26), Vec3.init(0.45, 0.05, 0.34), s_steel, s_steel);
    try ops.addBeam(
        m,
        Vec3.init(0, 0.72, -1.12),
        Vec3.init(0, butt_h * 0.78, -0.62),
        0.13,
        0.13,
        Vec3.init(1, 0, 0),
        s_steel,
    );

    m.transformRange(vs, chunker.simToWorld(p_out, fy), yaw);
}

fn emitUtilityAlcove(m: *CadMesh, p_face: Vec2, fy: f32, wall_h: f32, yaw: f32, inner_face: bool) !void {
    if (wall_h < 1.85) return;
    const vs = m.verts.items.len;
    const z_sgn: f32 = if (inner_face) 1.0 else -1.0;
    const y_base: f32 = if (inner_face) 0.34 else 0.74;
    const alc_h = @min(1.16, @max(0.62, wall_h - y_base - 0.36));
    const alc_y = y_base + alc_h * 0.5;
    try addBox5(m, Vec3.init(0, alc_y, z_sgn * 0.06), Vec3.init(0.76, alc_h * 0.5 + 0.09, 0.09), s_ind_dark, s_ind_cap);
    try addBox5(m, Vec3.init(0, alc_y, z_sgn * 0.12), Vec3.init(0.60, alc_h * 0.44, 0.06), s_tech, s_tech);
    for (0..3) |li| {
        const ly = alc_y - 0.24 + @as(f32, @floatFromInt(li)) * 0.24;
        try addBox5(m, Vec3.init(-0.10, ly, z_sgn * 0.165), Vec3.init(0.34, 0.032, 0.032), s_steel, s_steel);
    }
    try addBox5(m, Vec3.init(0.40, alc_y - 0.06, z_sgn * 0.17), Vec3.init(0.14, 0.22, 0.06), s_steel, s_steel);
    m.transformRange(vs, chunker.simToWorld(p_face, fy), yaw);
}

fn buildMassivePipeTrenchBreach(m: *CadMesh, bf: BreachFrame, seed: u32, is_north: bool) !void {
    const wh = bf.wall_h;
    const hg = bf.half_gap;
    const s_wall_end = @max(4.6, hg - 0.85);
    const w_tan = bf.wTan();
    const w_out = bf.wOut();
    const asym: f32 = if (is_north) -1.0 else 1.0;

    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const s_sh = sd * s_wall_end;
        const fy = bf.floorAt(s_sh, 0.0);
        const vs = m.verts.items.len;
        try addChamferCapBox(m, Vec3.init(0, wh * 0.46 - 0.35, 0), Vec3.init(0.95, wh * 0.46 + 0.35, bf.wall_thick * 0.56), 0.06, s_ind_wall, s_ind_cap);
        try addChamferCapBox(m, Vec3.init(-sd * 0.88, wh * 0.27 - 0.20, -0.18), Vec3.init(0.72, wh * 0.27 + 0.20, bf.wall_thick * 0.44), 0.05, s_ind_dark, s_ind_dark);
        try addBox5(m, Vec3.init(-sd * 0.36, 1.24, -0.26), Vec3.init(0.46, 1.02, 0.68), s_tech, s_steel);
        try addBox5(m, Vec3.init(-sd * 0.64, 1.26, -0.30), Vec3.init(0.14, 0.96, 0.64), s_flange_lt, s_flange_lt);
        m.transformRange(vs, bf.worldAt(s_sh, 0.0, fy), bf.yaw + sd * 0.03);

        try addShoulderTalusWedge(m, bf, s_sh - sd * 0.55, 0.45, sd, 1.25, 0.56, 2.05, s_ind_dark);

        const r_orig_hi = bf.worldAt(s_sh - sd * 0.70, 0.15, fy + wh * 0.66);
        try addWeldedRebarGrid(m, r_orig_hi, w_tan.mul(-sd), w_out, 1.85, 1.18, seed +% @as(u32, if (sd > 0) 17 else 37));
        const r_orig_lo = bf.worldAt(s_sh - sd * 1.28, -0.25, fy + wh * 0.36);
        try addWeldedRebarGrid(m, r_orig_lo, w_tan.mul(-sd), w_out, 1.35, 0.78, seed +% @as(u32, if (sd > 0) 59 else 73));
    }

    const bed_n: usize = 5;
    const bed_span = (s_wall_end - 0.6) * 2.0;
    const bed_step = bed_span / @as(f32, @floatFromInt(bed_n));
    for (0..bed_n) |bi| {
        const s_mid = -(s_wall_end - 0.6) + (@as(f32, @floatFromInt(bi)) + 0.5) * bed_step;
        const hb = hash1(@as(f32, @floatFromInt(bi)) * 3.1, 2.3, seed + 41);
        const top_h = 0.07 + 0.09 * hb;
        const d_shift = (hb - 0.5) * 0.24;
        const fy_b = bf.floorAt(s_mid, 0.25 + d_shift);
        const vs_b = m.verts.items.len;
        try addBox5(
            m,
            Vec3.init(0, (top_h - 0.35) * 0.5, 0),
            Vec3.init(bed_step * 0.48, (top_h + 0.35) * 0.5, 1.24 + 0.14 * hb),
            s_ind_dark,
            s_ind_dark,
        );
        if ((bi & 1) == 1) {
            try addBox5(m, Vec3.init(0, top_h + 0.015, 0.10), Vec3.init(bed_step * 0.40, 0.025, 0.34), s_tech, s_tech);
        }
        m.transformRange(vs_b, bf.worldAt(s_mid, 0.25 + d_shift, fy_b), bf.yaw + (hb - 0.5) * 0.04);
    }

    const PipeArc = struct {
        r: f32,
        d_bulk: f32,
        d_peak: f32,
        y_end: f32,
        y_mid: f32,
        s_skew: f32,
        surf: Surf,
        flange_s: Surf,
        smooth8: bool,
    };
    const pipes = [3]PipeArc{
        .{ .r = 0.70, .d_bulk = 0.35, .d_peak = 3.55, .y_end = 1.24, .y_mid = 1.16, .s_skew = 0.35 * asym, .surf = s_pipe_hero, .flange_s = s_flange_lt, .smooth8 = true },
        .{ .r = 0.45, .d_bulk = 0.10, .d_peak = 2.05, .y_end = 1.82, .y_mid = 1.72, .s_skew = -0.25 * asym, .surf = s_pipe_sec, .flange_s = s_steel, .smooth8 = true },
        .{ .r = 0.28, .d_bulk = -0.15, .d_peak = 0.85, .y_end = 0.76, .y_mid = 0.70, .s_skew = 0.55 * asym, .surf = s_pipe_dk, .flange_s = s_steel, .smooth8 = false },
    };

    for (pipes) |pp| {
        const s_ext = s_wall_end + 1.45;
        const s_pts = [9]f32{
            -s_ext,
            -s_wall_end * 0.86,
            -s_wall_end * 0.62,
            -s_wall_end * 0.34,
            pp.s_skew,
            s_wall_end * 0.34,
            s_wall_end * 0.62,
            s_wall_end * 0.86,
            s_ext,
        };
        const d_frac = [9]f32{ 0.0, 0.24, 0.68, 0.96, 1.04, 0.96, 0.68, 0.24, 0.0 };
        const y_frac = [9]f32{ 0.0, 0.10, 0.52, 0.90, 1.00, 0.90, 0.52, 0.10, 0.0 };
        var w_pts: [9]Vec3 = undefined;
        for (0..9) |pi| {
            const d_o = pp.d_bulk + (pp.d_peak - pp.d_bulk) * d_frac[pi];
            const fy_p = bf.floorAt(s_pts[pi], d_o * 0.5);
            const yh = pp.y_end + (pp.y_mid - pp.y_end) * y_frac[pi];
            w_pts[pi] = bf.worldAt(s_pts[pi], d_o, fy_p + yh);
        }
        if (pp.smooth8) {
            try addFlangedPipe(8, m, &w_pts, pp.r, 1, pp.surf, pp.flange_s);
        } else {
            try addFlangedPipe(6, m, &w_pts, pp.r, 1, pp.surf, pp.flange_s);
        }
    }

    const SaddleSpec = struct { sx: f32, df: f32, yf: f32 };
    const saddles = [3]SaddleSpec{
        .{ .sx = -s_wall_end * 0.48, .df = 0.82, .yf = 0.72 },
        .{ .sx = 0.15 * asym, .df = 1.04, .yf = 1.00 },
        .{ .sx = s_wall_end * 0.48, .df = 0.82, .yf = 0.72 },
    };
    for (saddles) |sd_sp| {
        const d1 = pipes[0].d_bulk + (pipes[0].d_peak - pipes[0].d_bulk) * sd_sp.df;
        const d2 = pipes[1].d_bulk + (pipes[1].d_peak - pipes[1].d_bulk) * sd_sp.df;
        const d3 = pipes[2].d_bulk + (pipes[2].d_peak - pipes[2].d_bulk) * sd_sp.df;
        const y1 = pipes[0].y_end + (pipes[0].y_mid - pipes[0].y_end) * sd_sp.yf;
        const y2 = pipes[1].y_end + (pipes[1].y_mid - pipes[1].y_end) * sd_sp.yf;
        const y3 = pipes[2].y_end + (pipes[2].y_mid - pipes[2].y_end) * sd_sp.yf;

        const fy = bf.floorAt(sd_sp.sx, d2);
        const vs = m.verts.items.len;
        const z1 = d2 - d1;
        const z3 = d2 - d3;
        const bot1 = y1 - pipes[0].r;
        const bot2 = y2 - pipes[1].r;
        const bot3 = y3 - pipes[2].r;
        const z_span_mid = (z1 + z3) * 0.5;
        const z_span_half = @abs(z3 - z1) * 0.5 + 0.62;

        try addChamferCapBox(m, Vec3.init(0, -0.45, z_span_mid), Vec3.init(0.46, 0.82, z_span_half), 0.05, s_ind_wall, s_ind_cap);
        try addChamferCapBox(m, Vec3.init(0, (bot1 + 0.14) * 0.5 - 0.10, z1), Vec3.init(0.44, (bot1 + 0.14) * 0.5 + 0.10, 0.72), 0.04, s_ind_cap, s_ind_cap);
        try addBox5(m, Vec3.init(0, bot1 + 0.04, z1), Vec3.init(0.48, 0.06, 0.76), s_flange_lt, s_flange_lt);
        try ops.addBeam(m, Vec3.init(0, bot1 + 0.04, z1 - 0.68), Vec3.init(0, y1 + pipes[0].r * 0.88, z1 - 0.48), 0.16, 0.09, Vec3.init(1, 0, 0), s_flange_lt);
        try ops.addBeam(m, Vec3.init(0, bot1 + 0.04, z1 + 0.68), Vec3.init(0, y1 + pipes[0].r * 0.88, z1 + 0.48), 0.16, 0.09, Vec3.init(1, 0, 0), s_flange_lt);
        try addBox5(m, Vec3.init(0, y1 + pipes[0].r + 0.03, z1), Vec3.init(0.18, 0.065, 0.58), s_flange_lt, s_flange_lt);
        try addBox5(m, Vec3.init(0, bot2 * 0.5 + 0.12, 0.0), Vec3.init(0.28, bot2 * 0.5 - 0.10, 0.46), s_tech, s_steel);
        try addBox5(m, Vec3.init(0, bot2 + 0.03, 0.0), Vec3.init(0.34, 0.065, 0.54), s_steel, s_steel);
        try addBox5(m, Vec3.init(0, bot3 * 0.5 + 0.05, z3), Vec3.init(0.32, bot3 * 0.5 + 0.08, 0.34), s_ind_dark, s_steel);
        m.transformRange(vs, bf.worldAt(sd_sp.sx, d2, fy), bf.yaw);
    }

    for (0..6) |ci| {
        const fc = @as(f32, @floatFromInt(ci)) - 2.5;
        const h1 = hash1(@as(f32, @floatFromInt(ci)) * 2.9, 1.3, seed + 101);
        const h2 = hash1(@as(f32, @floatFromInt(ci)) * 4.7, 5.1, seed + 139);
        const d_a = 0.25 + fc * 0.24 + (h1 - 0.5) * 0.25;
        const d_b = 0.35 + fc * 0.22 + (h2 - 0.5) * 0.28;
        const p0 = bf.worldAt(-(s_wall_end - 0.55), d_a, bf.floor_a + 2.02 + fc * 0.10 + h1 * 0.20);
        const p1 = bf.worldAt((s_wall_end - 0.55), d_b, bf.floor_b + 1.96 - fc * 0.09 + h2 * 0.18);
        const sag = 0.68 + 0.44 * h1 + @abs(fc) * 0.13;
        const mid_out = 0.45 + h2 * 1.10;
        try addCable4(m, p0, p1, sag, w_out.mul(mid_out), 0.048 + 0.014 * h1, 8, s_cable);
    }

    try addTiltedSlab(m, bf.simAt(-s_wall_end + 1.4, 1.75), 1.45, 0.26, 0.96, bf.yaw + 0.26, 0.24, -0.14, seed + 181, true);
    try addTiltedSlab(m, bf.simAt(s_wall_end - 1.5, 1.85), 1.35, 0.24, 0.88, bf.yaw - 0.32, 0.22, 0.16, seed + 193, true);
    try addAngularRubbleSlope(m, bf.simAt(-s_wall_end + 1.6, 1.55), bf.tan, bf.out, 2.1, 0.95, 5, seed + 223);
    try addAngularRubbleSlope(m, bf.simAt(s_wall_end - 1.6, 1.55), bf.tan, bf.out, 2.1, 0.95, 5, seed + 251);
}

fn buildWestCurvedCulvertBreach(m: *CadMesh, bf: BreachFrame, seed: u32) !void {
    const wh = bf.wall_h;
    const hg = bf.half_gap;
    const s_wall_end = @max(4.4, hg - 0.55);
    const w_tan = bf.wTan();
    const w_out = bf.wOut();

    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const s_sh = sd * s_wall_end;
        const fy = bf.floorAt(s_sh, 0.9);
        const vs = m.verts.items.len;
        try addChamferCapBox(m, Vec3.init(0, wh * 0.48 - 0.35, -1.25), Vec3.init(0.82, wh * 0.48 + 0.35, 1.65), 0.06, s_ind_wall, s_ind_cap);
        try addChamferCapBox(m, Vec3.init(-sd * 0.55, wh * 0.28 - 0.25, -2.55), Vec3.init(0.58, wh * 0.28 + 0.25, 0.62), 0.05, s_ind_dark, s_ind_dark);
        try addBox5(m, Vec3.init(-sd * 0.78, wh * 0.38 - 0.15, -0.75), Vec3.init(0.24, wh * 0.38 + 0.15, 1.25), s_ind_dark, s_ind_dark);
        m.transformRange(vs, bf.worldAt(s_sh, 0.0, fy), bf.yaw + sd * 0.08);

        try addShoulderTalusWedge(m, bf, s_sh - sd * 0.55, 0.95, sd, 1.15, 0.54, 1.85, s_ind_dark);

        const r_pos = bf.worldAt(s_sh - sd * 0.85, 0.85, fy + wh * 0.62);
        try addWeldedRebarGrid(m, r_pos, w_tan.mul(-sd), w_out, 1.65, 1.10, seed +% @as(u32, if (sd > 0) 19 else 43));
    }

    {
        const fy_f = bf.floorAt(0.0, 0.75);
        const vs_f = m.verts.items.len;
        try addBox5(m, Vec3.init(0, -0.10, -0.45), Vec3.init(s_wall_end - 0.4, 0.22, 1.45), s_ind_dark, s_ind_dark);
        m.transformRange(vs_f, bf.worldAt(0.0, 0.35, fy_f), bf.yaw);
    }

    const arch_segs: usize = 10;
    for (0..arch_segs) |ai| {
        const t0 = @as(f32, @floatFromInt(ai)) / @as(f32, @floatFromInt(arch_segs));
        const t1 = @as(f32, @floatFromInt(ai + 1)) / @as(f32, @floatFromInt(arch_segs));
        const tm = (t0 + t1) * 0.5;
        const ang0 = (t0 - 0.5) * std.math.pi;
        const ang1 = (t1 - 0.5) * std.math.pi;
        const s0 = @sin(ang0) * (s_wall_end - 0.10);
        const s1 = @sin(ang1) * (s_wall_end - 0.10);
        const d0 = 0.20 + @cos(ang0) * 2.70;
        const d1 = 0.20 + @cos(ang1) * 2.70;

        const dist_center = @abs(tm - 0.5) * 2.0;
        const h_arch: f32 = if (ai == 4 or ai == 5)
            0.16 + 0.10 * hash1(@as(f32, @floatFromInt(ai)) * 3.1, 1.7, seed)
        else if (ai == 3 or ai == 6)
            1.48 + 0.28 * hash1(@as(f32, @floatFromInt(ai)) * 4.3, 2.9, seed)
        else
            wh * (0.82 + 0.22 * dist_center);

        const p0_in = bf.simAt(s0, d0 - 0.55);
        const p1_in = bf.simAt(s1, d1 - 0.55);
        const p0_out = bf.simAt(s0, d0 + 0.45);
        const p1_out = bf.simAt(s1, d1 + 0.45);
        const f0 = T.floor(p0_out);
        const f1 = T.floor(p1_out);
        const f_bot = @min(f0, f1) - 1.35;
        const surf_w = if (ai == 4 or ai == 5) s_ind_dark else s_ind_wall;

        try m.addQuad(
            chunker.simToWorld(p1_out, f_bot),
            chunker.simToWorld(p0_out, f_bot),
            chunker.simToWorld(p0_out, f0 + h_arch),
            chunker.simToWorld(p1_out, f1 + h_arch),
            surf_w,
        );
        try m.addQuad(
            chunker.simToWorld(p0_in, f_bot),
            chunker.simToWorld(p1_in, f_bot),
            chunker.simToWorld(p1_in, f1 + h_arch),
            chunker.simToWorld(p0_in, f0 + h_arch),
            s_ind_dark,
        );
        try m.addQuad(
            chunker.simToWorld(p0_in, f0 + h_arch),
            chunker.simToWorld(p1_in, f1 + h_arch),
            chunker.simToWorld(p1_out, f1 + h_arch),
            chunker.simToWorld(p0_out, f0 + h_arch),
            if (ai == 4 or ai == 5) s_ind_dark else s_ind_cap,
        );
        if (ai == 3) {
            try m.addQuad(
                chunker.simToWorld(p1_in, f_bot),
                chunker.simToWorld(p1_out, f_bot),
                chunker.simToWorld(p1_out, f1 + h_arch),
                chunker.simToWorld(p1_in, f1 + h_arch),
                s_ind_dark,
            );
            const crown_p = bf.worldAt(s1, d1, f1 + h_arch * 0.72);
            try addWeldedRebarGrid(m, crown_p, w_tan, w_out, 1.35, 0.85, seed + 111);
        } else if (ai == 6) {
            try m.addQuad(
                chunker.simToWorld(p0_out, f_bot),
                chunker.simToWorld(p0_in, f_bot),
                chunker.simToWorld(p0_in, f0 + h_arch),
                chunker.simToWorld(p0_out, f0 + h_arch),
                s_ind_dark,
            );
            const crown_p = bf.worldAt(s0, d0, f0 + h_arch * 0.72);
            try addWeldedRebarGrid(m, crown_p, w_tan.mul(-1.0), w_out, 1.35, 0.85, seed + 127);
        }

        if (ai == 1 or ai == 3 or ai == 6 or ai == 8) {
            const p_rib = bf.simAt((s0 + s1) * 0.5, (d0 + d1) * 0.5 + 0.45);
            const r_ang = std.math.atan2(p1_out.y - p0_out.y, p1_out.x - p0_out.x);
            const vs_r = m.verts.items.len;
            try addTrapezoidButtress(m, 0.34, -1.25, h_arch + 0.14, 0.18, -0.78, -0.32, s_ind_cap, s_ind_cap);
            m.transformRange(vs_r, chunker.simToWorld(p_rib, (f0 + f1) * 0.5), r_ang);
        }
    }

    const fy_c = bf.floor_c;
    try ops.addIBeam(m, bf.worldAt(-s_wall_end + 0.2, 1.25, fy_c + 2.15), bf.worldAt(-1.6, 2.35, fy_c + 1.85), 0.24, 0.32, 0.045, Vec3.init(0, 1, 0), s_steel);
    try ops.addIBeam(m, bf.worldAt(s_wall_end - 0.2, 1.15, fy_c + 2.25), bf.worldAt(1.8, 2.20, fy_c + 1.62), 0.24, 0.32, 0.045, Vec3.init(0, 1, 0), s_steel);
    try ops.addIBeam(m, bf.worldAt(-s_wall_end + 0.3, 0.40, fy_c + 1.50), bf.worldAt(-2.4, 0.95, fy_c + 1.38), 0.20, 0.26, 0.040, Vec3.init(0, 1, 0), s_steel);
    try ops.addIBeam(m, bf.worldAt(s_wall_end - 0.3, 0.35, fy_c + 1.60), bf.worldAt(2.5, 1.10, fy_c + 1.05), 0.20, 0.26, 0.040, Vec3.init(0, 1, 0), s_steel);

    const stubs = [3]struct { s0: f32, s1: f32, d0: f32, d1: f32, h0: f32, h1: f32, r: f32 }{
        .{ .s0 = -s_wall_end - 0.5, .s1 = -2.2, .d0 = 0.5, .d1 = 1.65, .h0 = 1.08, .h1 = 0.92, .r = 0.32 },
        .{ .s0 = s_wall_end + 0.5, .s1 = 2.4, .d0 = 0.4, .d1 = 1.55, .h0 = 1.18, .h1 = 1.02, .r = 0.26 },
        .{ .s0 = -1.2, .s1 = -0.3, .d0 = -0.4, .d1 = 2.35, .h0 = 0.96, .h1 = 0.72, .r = 0.22 },
    };
    for (stubs) |st| {
        const p0 = bf.worldAt(st.s0, st.d0, bf.floorAt(st.s0, st.d0) + st.h0);
        const p1 = bf.worldAt(st.s1, st.d1, bf.floorAt(st.s1, st.d1) + st.h1);
        try addFlangedPipe(6, m, &.{ p0, p1 }, st.r, 1, s_pipe_sec, s_flange_lt);
    }

    for (0..5) |ci| {
        const fc = @as(f32, @floatFromInt(ci)) - 2.0;
        const h1 = hash1(@as(f32, @floatFromInt(ci)) * 3.7, 2.1, seed + 157);
        const p0 = bf.worldAt(-s_wall_end + 0.5, 1.35 + fc * 0.28, bf.floor_a + 1.95 + fc * 0.12);
        const p1 = bf.worldAt(s_wall_end - 0.5, 1.45 + fc * 0.24, bf.floor_b + 1.88 - fc * 0.10);
        try addCable4(m, p0, p1, 0.85 + 0.45 * h1 + @abs(fc) * 0.14, w_out.mul(0.80 + 0.40 * h1), 0.050, 7, s_cable);
    }

    try addTiltedSlab(m, bf.simAt(-0.7, 1.95), 1.65, 0.28, 1.08, bf.yaw + 0.18, 0.26, -0.12, seed + 211, true);
    try addTiltedSlab(m, bf.simAt(1.4, 2.45), 1.35, 0.24, 0.92, bf.yaw - 0.30, 0.22, 0.16, seed + 229, true);
    try addAngularRubbleSlope(m, bf.simAt(0.0, 1.85), bf.tan, bf.out, 3.2, 1.15, 9, seed + 241);
}

fn buildJaggedRebarBreach(m: *CadMesh, bf: BreachFrame, seed: u32) !void {
    const wh = bf.wall_h;
    const hg = bf.half_gap;
    const w_tan = bf.wTan();
    const w_out = bf.wOut();

    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const s_sh = sd * hg;
        const fy = bf.floorAt(s_sh, 0.0);
        const vs = m.verts.items.len;
        try addChamferCapBox(m, Vec3.init(0, wh * 0.46 - 0.30, 0), Vec3.init(0.76, wh * 0.46 + 0.30, bf.wall_thick * 0.54), 0.05, s_ind_wall, s_ind_cap);
        try addChamferCapBox(m, Vec3.init(-sd * 0.72, wh * 0.28 - 0.15, -0.12), Vec3.init(0.55, wh * 0.28 + 0.15, bf.wall_thick * 0.40), 0.04, s_ind_dark, s_ind_dark);
        m.transformRange(vs, bf.worldAt(s_sh, 0.0, fy), bf.yaw + sd * 0.04);

        try addShoulderTalusWedge(m, bf, s_sh - sd * 0.50, 0.35, sd, 1.05, 0.48, 1.65, s_ind_dark);

        try addWeldedRebarGrid(m, bf.worldAt(s_sh - sd * 0.58, 0.05, fy + wh * 0.62), w_tan.mul(-sd), w_out, 1.65, 1.12, seed +% @as(u32, if (sd > 0) 23 else 47));
    }

    try ops.addIBeam(m, bf.worldAt(-hg - 0.2, 0.15, bf.floor_a + 1.85), bf.worldAt(-1.15, 0.55, bf.floor_a + 1.48), 0.22, 0.28, 0.042, Vec3.init(0, 1, 0), s_steel);
    try ops.addIBeam(m, bf.worldAt(hg + 0.2, -0.10, bf.floor_b + 1.92), bf.worldAt(1.25, 0.28, bf.floor_b + 1.78), 0.22, 0.28, 0.042, Vec3.init(0, 1, 0), s_steel);
    try ops.addIBeam(m, bf.worldAt(-hg - 0.1, -0.35, bf.floor_a + 1.12), bf.worldAt(-1.55, 0.15, bf.floor_a + 0.96), 0.18, 0.22, 0.036, Vec3.init(0, 1, 0), s_steel);

    for (0..4) |ci| {
        const fc = @as(f32, @floatFromInt(ci)) - 1.5;
        const h1 = hash1(@as(f32, @floatFromInt(ci)) * 3.3, 1.9, seed + 83);
        const p0 = bf.worldAt(-(hg - 0.35), 0.20 + fc * 0.28, bf.floor_a + 1.68 + fc * 0.10);
        const p1 = bf.worldAt((hg - 0.35), 0.28 + fc * 0.24, bf.floor_b + 1.62 - fc * 0.08);
        try addCable4(m, p0, p1, 0.68 + 0.42 * h1 + @abs(fc) * 0.14, w_out.mul(0.32 + 0.28 * h1), 0.048, 7, s_cable);
    }

    try addTiltedSlab(m, bf.simAt(-0.8, 1.55), 1.35, 0.24, 0.92, bf.yaw + 0.22, 0.26, -0.14, seed + 131, true);
    try addTiltedSlab(m, bf.simAt(1.1, 1.85), 1.15, 0.22, 0.80, bf.yaw - 0.34, 0.22, 0.16, seed + 149, false);
    try addAngularRubbleSlope(m, bf.simAt(0.0, 1.55), bf.tan, bf.out, 2.5, 0.95, 7, seed + 163);
}

fn buildEastSlabCollapseBreach(m: *CadMesh, bf: BreachFrame, seed: u32, is_mid: bool) !void {
    const wh = bf.wall_h;
    const hg = bf.half_gap;
    const s_wall_end = @max(3.6, hg - 0.80);
    const w_tan = bf.wTan();
    const w_out = bf.wOut();
    const asym: f32 = if (is_mid) -1.0 else 1.0;

    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const s_sh = sd * s_wall_end;
        const fy = bf.floorAt(s_sh, 0.0);
        const vs = m.verts.items.len;
        try addChamferCapBox(m, Vec3.init(0, wh * 0.47 - 0.35, 0), Vec3.init(0.86, wh * 0.47 + 0.35, bf.wall_thick * 0.55), 0.06, s_ind_wall, s_ind_cap);
        try addChamferCapBox(m, Vec3.init(-sd * 0.78, wh * 0.26 - 0.18, -0.16), Vec3.init(0.64, wh * 0.26 + 0.18, bf.wall_thick * 0.42), 0.05, s_ind_dark, s_ind_dark);
        if (is_mid and sd < 0.0) {
            try addChamferCapBox(m, Vec3.init(1.10, wh * 0.86, -0.05), Vec3.init(0.92, 0.26, bf.wall_thick * 0.45), 0.04, s_ind_wall, s_ind_cap);
        }
        m.transformRange(vs, bf.worldAt(s_sh, 0.0, fy), bf.yaw + sd * 0.05);

        try addShoulderTalusWedge(m, bf, s_sh - sd * 0.55, 0.40, sd, 1.25, 0.60, 2.05, s_ind_dark);

        try addWeldedRebarGrid(m, bf.worldAt(s_sh - sd * 0.64, 0.10, fy + wh * 0.64), w_tan.mul(-sd), w_out, 1.80, 1.15, seed +% @as(u32, if (sd > 0) 29 else 53));
        try addWeldedRebarGrid(m, bf.worldAt(s_sh - sd * 1.08, -0.25, fy + wh * 0.34), w_tan.mul(-sd), w_out, 1.25, 0.72, seed +% @as(u32, if (sd > 0) 67 else 89));
    }

    {
        const fy_f = bf.floorAt(0.0, 0.2);
        const vs_f = m.verts.items.len;
        try addBox5(m, Vec3.init(0, -0.11, 0), Vec3.init(s_wall_end - 0.5, 0.22, 1.18), s_ind_dark, s_ind_dark);
        m.transformRange(vs_f, bf.worldAt(0.0, 0.15, fy_f), bf.yaw);
    }

    const SlabSpec = struct { s: f32, d: f32, len: f32, thk: f32, wid: f32, dyaw: f32, pitch: f32, roll: f32, rebar: bool };
    const slabs = [4]SlabSpec{
        .{ .s = -1.65 * asym, .d = 1.25, .len = 2.05, .thk = 0.28, .wid = 1.45, .dyaw = 0.14 * asym, .pitch = 0.44, .roll = -0.14 * asym, .rebar = true },
        .{ .s = 1.75 * asym, .d = 1.55, .len = 1.85, .thk = 0.26, .wid = 1.32, .dyaw = -0.24 * asym, .pitch = 0.35, .roll = 0.18 * asym, .rebar = true },
        .{ .s = 0.15 * asym, .d = 2.45, .len = 1.60, .thk = 0.22, .wid = 1.12, .dyaw = 0.34 * asym, .pitch = 0.28, .roll = 0.11 * asym, .rebar = true },
        .{ .s = -2.35 * asym, .d = 1.95, .len = 1.35, .thk = 0.22, .wid = 0.98, .dyaw = -0.38 * asym, .pitch = 0.31, .roll = -0.18 * asym, .rebar = false },
    };
    for (slabs, 0..) |sl, si| {
        try addTiltedSlab(
            m,
            bf.simAt(sl.s, sl.d),
            sl.len,
            sl.thk,
            sl.wid,
            bf.yaw + sl.dyaw,
            sl.pitch,
            sl.roll,
            seed +% 120 +% @as(u32, @intCast(si)) * 23,
            sl.rebar,
        );
    }

    try ops.addIBeam(m, bf.worldAt(-s_wall_end - 0.2, 0.20, bf.floor_a + 1.95), bf.worldAt(-1.9, 0.95, bf.floor_a + 1.62), 0.22, 0.28, 0.042, Vec3.init(0, 1, 0), s_steel);
    try ops.addIBeam(m, bf.worldAt(s_wall_end + 0.2, 0.10, bf.floor_b + 1.88), bf.worldAt(2.0, 0.85, bf.floor_b + 1.70), 0.22, 0.28, 0.042, Vec3.init(0, 1, 0), s_steel);
    try ops.addIBeam(m, bf.worldAt(-s_wall_end - 0.1, -0.35, bf.floor_a + 1.25), bf.worldAt(-2.3, 0.35, bf.floor_a + 1.05), 0.18, 0.22, 0.036, Vec3.init(0, 1, 0), s_steel);
    try ops.addIBeam(m, bf.worldAt(s_wall_end + 0.1, -0.25, bf.floor_b + 1.30), bf.worldAt(2.2, 0.55, bf.floor_b + 0.92), 0.18, 0.22, 0.036, Vec3.init(0, 1, 0), s_steel);

    try addFlangedPipe(
        6,
        m,
        &.{
            bf.worldAt(-s_wall_end - 0.5, 0.10, bf.floor_a + 1.08),
            bf.worldAt(-2.4, 0.72, bf.floor_a + 0.92),
        },
        0.26,
        1,
        s_pipe_sec,
        s_flange_lt,
    );
    try addFlangedPipe(
        6,
        m,
        &.{
            bf.worldAt(s_wall_end + 0.5, 0.25, bf.floor_b + 1.15),
            bf.worldAt(2.5, 0.95, bf.floor_b + (if (is_mid) @as(f32, 0.62) else @as(f32, 0.98))),
        },
        0.21,
        1,
        s_pipe_dk,
        s_steel,
    );
    try addFlangedPipe(
        6,
        m,
        &.{
            bf.worldAt(-s_wall_end - 0.4, -0.30, bf.floor_a + 1.56),
            bf.worldAt(-2.8, 0.18, bf.floor_a + 1.44),
        },
        0.16,
        1,
        s_pipe_sec,
        s_steel,
    );

    for (0..5) |ci| {
        const fc = @as(f32, @floatFromInt(ci)) - 2.0;
        const h1 = hash1(@as(f32, @floatFromInt(ci)) * 4.1, 2.7, seed + 197);
        const p0 = bf.worldAt(-(s_wall_end - 0.35), 0.25 + fc * 0.26, bf.floor_a + 1.80 + fc * 0.10);
        const p1 = bf.worldAt((s_wall_end - 0.35), 0.35 + fc * 0.24, bf.floor_b + 1.72 - fc * 0.09);
        try addCable4(m, p0, p1, 0.78 + 0.48 * h1 + @abs(fc) * 0.14, w_out.mul(0.65 + 0.55 * h1), 0.050, 7, s_cable);
    }

    try addAngularRubbleSlope(m, bf.simAt(0.0, 1.55), bf.tan, bf.out, 3.6, 1.10, 10, seed + 257);
}

fn buildParapetVBreach(m: *CadMesh, bf: BreachFrame, seed: u32, is_nw: bool) !void {
    const wh = bf.wall_h;
    const hg = bf.half_gap;
    const w_tan = bf.wTan();
    const w_out = bf.wOut();
    const asym: f32 = if (is_nw) -1.0 else 1.0;

    for ([_]f32{ -1.0, 1.0 }) |sd| {
        const s_sh = sd * hg;
        const fy = bf.floorAt(s_sh, 0.0);
        const vs = m.verts.items.len;
        try addChamferCapBox(m, Vec3.init(0, wh * 0.72, 0), Vec3.init(0.70, wh * 0.32, bf.wall_thick * 0.54), 0.05, s_ind_wall, s_ind_cap);
        try addChamferCapBox(m, Vec3.init(-sd * 0.92, wh * 0.84 - (if (sd * asym > 0) @as(f32, 0.14) else @as(f32, 0.0)), -0.06), Vec3.init(0.76, 0.22, bf.wall_thick * 0.46), 0.04, s_ind_dark, s_ind_cap);
        m.transformRange(vs, bf.worldAt(s_sh, 0.0, fy), bf.yaw + sd * 0.04);

        try addShoulderTalusWedge(m, bf, s_sh - sd * 0.45, 0.35, sd, 0.95, 0.44, 1.55, s_ind_dark);

        try addWeldedRebarGrid(m, bf.worldAt(s_sh - sd * 0.72, 0.05, fy + wh * 0.74), w_tan.mul(-sd), w_out, 1.45, 0.92, seed +% @as(u32, if (sd > 0) 31 else 61));
    }

    try ops.addIBeam(
        m,
        bf.worldAt(-hg * asym, 0.12, bf.floor_c + wh * 0.78),
        bf.worldAt(-0.7 * asym, 0.45, bf.floor_c + wh * 0.62),
        0.19,
        0.24,
        0.038,
        Vec3.init(0, 1, 0),
        s_steel,
    );

    for (0..4) |ci| {
        const fc = @as(f32, @floatFromInt(ci)) - 1.5;
        const h1 = hash1(@as(f32, @floatFromInt(ci)) * 2.7, 3.5, seed + 97);
        const p0 = bf.worldAt(-(hg - 0.30), 0.18 + fc * 0.26, bf.floor_a + wh * 0.78 + fc * 0.08);
        const p1 = bf.worldAt((hg - 0.30), 0.24 + fc * 0.24, bf.floor_b + wh * 0.74 - fc * 0.07);
        try addCable4(m, p0, p1, 0.56 + 0.36 * h1 + @abs(fc) * 0.11, w_out.mul(0.28 + 0.24 * h1), 0.044, 6, s_cable);
    }

    try addTiltedSlab(m, bf.simAt(0.5 * asym, 1.65), 1.40, 0.22, 0.88, bf.yaw + 0.24 * asym, 0.24, -0.14 * asym, seed + 151, true);
    try addAngularRubbleSlope(m, bf.simAt(0.0, 1.55), bf.tan, bf.out, 2.5, 0.90, 7, seed + 179);
}

fn addWeldedRebarGrid(
    m: *CadMesh,
    origin: Vec3,
    out_dir: Vec3,
    depth_dir: Vec3,
    reach: f32,
    height: f32,
    seed: u32,
) !void {
    const fwd = out_dir.norm();
    const dep_raw = depth_dir.sub(fwd.mul(depth_dir.dot(fwd)));
    const dep = if (dep_raw.dot(dep_raw) > 1e-6) dep_raw.norm() else Vec3.init(0, 0, 1);

    for (0..2) |layer| {
        const lf: f32 = if (layer == 0) -0.26 else 0.26;
        const l_orig = origin.add(dep.mul(lf));
        const l_seed = seed +% @as(u32, @intCast(layer)) * 97;
        const rod_s = if (layer == 0) s_rebar_dk else s_rebar_lt;

        const n_horiz: usize = 5;
        for (0..n_horiz) |hi| {
            const fh = (@as(f32, @floatFromInt(hi)) / @as(f32, @floatFromInt(n_horiz - 1)) - 0.5) * height;
            const h1 = hash1(@as(f32, @floatFromInt(hi)) * 2.3, 1.1, l_seed);
            const h2 = hash1(@as(f32, @floatFromInt(hi)) * 5.7, 3.9, l_seed + 19);
            const bar_len = reach * (0.55 + 0.45 * h1);
            const p0 = l_orig.add(Vec3.init(0, fh, 0)).sub(fwd.mul(0.28));
            const p1 = p0.add(fwd.mul(bar_len * 0.68)).add(dep.mul((h2 - 0.5) * 0.08));
            const p2 = p1.add(fwd.mul(bar_len * 0.36)).add(dep.mul((h2 - 0.5) * 0.24)).sub(Vec3.init(0, 0.08 + h1 * 0.24, 0));
            try addRod3(m, p0, p1, 0.025, rod_s);
            try addRod3(m, p1, p2, 0.022, rod_s);
        }

        for (0..3) |vi| {
            const frac = 0.20 + @as(f32, @floatFromInt(vi)) * 0.24;
            const h3 = hash1(@as(f32, @floatFromInt(vi)) * 6.7, 4.3, l_seed + 41);
            const base = l_orig.add(fwd.mul(reach * frac));
            const bot = base.sub(Vec3.init(0, height * (0.48 + 0.14 * h3), 0));
            const top = base.add(Vec3.init(0, height * (0.50 + 0.18 * (1.0 - h3)), 0)).add(fwd.mul((h3 - 0.5) * 0.14));
            try addRod3(m, bot, top, 0.021, rod_s);
        }
    }
}

fn addTiltedSlab(
    m: *CadMesh,
    sim_pos: Vec2,
    len_x: f32,
    thick_y: f32,
    width_z: f32,
    yaw: f32,
    pitch: f32,
    roll: f32,
    seed: u32,
    with_rebar: bool,
) !void {
    const fy = T.floor(sim_pos);
    const vs = m.verts.items.len;
    const hx = len_x * 0.5;
    const hy = thick_y * 0.5;
    const hz = width_z * 0.5;
    const lift = @sin(@abs(pitch)) * hz * 0.36 + hy * 0.22;
    try m.addBox(Vec3.init(0, 0, 0), Vec3.init(hx, hy, hz), s_ind_dark, s_ind_wall);
    const sx = (hash1(sim_pos.x * 0.3, sim_pos.y * 0.3, seed) - 0.5) * hx * 0.55;
    try addBox5(m, Vec3.init(sx, hy + 0.03, -hz * 0.16), Vec3.init(hx * 0.48, 0.04, hz * 0.44), s_ind_dark, s_ind_cap);
    if (with_rebar) {
        for (0..3) |ri| {
            const rx = (@as(f32, @floatFromInt(ri)) - 1.0) * (hx * 0.56);
            const h1 = hash1(@as(f32, @floatFromInt(ri)) * 4.1, 2.3, seed + 17);
            const p0 = Vec3.init(rx, 0.02, hz - 0.12);
            const p1 = Vec3.init(rx + (h1 - 0.5) * 0.14, 0.05 + h1 * 0.10, hz + 0.52 + h1 * 0.30);
            try addRod3(m, p0, p1, 0.023, s_rebar_dk);
        }
    }
    transformRange3D(m, vs, chunker.simToWorld(sim_pos, fy + lift), yaw, pitch, roll);
}

fn addShoulderTalusWedge(
    m: *CadMesh,
    bf: BreachFrame,
    s_anchor: f32,
    d_anchor: f32,
    sd: f32,
    half_w: f32,
    peak_h: f32,
    reach: f32,
    surf: Surf,
) !void {
    const fy = bf.floorAt(s_anchor, d_anchor);
    const vs = m.verts.items.len;
    try addTrapezoidButtress(m, half_w, -0.55, peak_h, 0.40, -reach, -0.28, surf, surf);
    m.transformRange(vs, bf.worldAt(s_anchor, d_anchor, fy), bf.yaw + sd * 0.92);
}

fn addAngularRubbleSlope(
    m: *CadMesh,
    center_sim: Vec2,
    tan_dir: Vec2,
    out_dir: Vec2,
    half_len: f32,
    half_dep: f32,
    count: usize,
    seed: u32,
) !void {
    for (0..count) |ri| {
        const fi: f32 = @floatFromInt(ri);
        const hs = (hash1(fi * 3.7, 1.3, seed) - 0.5) * 2.0;
        const hd = (hash1(fi * 5.9, 4.7, seed + 19) - 0.5) * 2.0;
        const sp = Vec2{
            .x = center_sim.x + tan_dir.x * (hs * half_len) + out_dir.x * (hd * half_dep),
            .y = center_sim.y + tan_dir.y * (hs * half_len) + out_dir.y * (hd * half_dep),
        };
        const fy = T.floor(sp);
        const hx = 0.21 + 0.27 * hash1(fi * 7.3, 2.9, seed + 37);
        const hz = 0.17 + 0.22 * hash1(fi * 8.3, 5.3, seed + 71);
        const top_h = 0.06 + 0.16 * hash1(fi * 4.3, 8.1, seed + 53);
        const ang = hash1(fi * 6.1, 9.7, seed + 89) * std.math.tau;
        const pitch = 0.08 + 0.24 * hash1(fi * 2.3, 6.7, seed + 107);
        const roll = (hash1(fi * 9.1, 3.3, seed + 127) - 0.5) * 0.28;
        const t_seed = [4]f32{
            hash1(fi * 1.9, 7.1, seed + 143),
            hash1(fi * 4.7, 2.1, seed + 157),
            hash1(fi * 6.3, 5.9, seed + 173),
            hash1(fi * 8.1, 1.7, seed + 191),
        };
        const top_surf = if ((ri & 1) == 0) s_ind_dark else s_ind_wall;
        const vs = m.verts.items.len;
        try addBuriedShard(m, hx, -0.35, top_h, hz, t_seed, s_ind_dark, top_surf);
        transformRange3D(m, vs, chunker.simToWorld(sp, fy), ang, pitch, roll);
    }
}

fn addBuriedShard(
    m: *CadMesh,
    hx: f32,
    y_bot: f32,
    y_top: f32,
    hz: f32,
    taper: [4]f32,
    side: Surf,
    top: Surf,
) !void {
    const p000 = Vec3.init(-hx, y_bot, -hz);
    const p100 = Vec3.init(hx, y_bot, -hz);
    const p101 = Vec3.init(hx, y_bot, hz);
    const p001 = Vec3.init(-hx, y_bot, hz);

    const tx0 = -hx * (0.68 + 0.22 * taper[0]);
    const tx1 = hx * (0.70 + 0.22 * taper[1]);
    const tz0 = -hz * (0.68 + 0.22 * taper[2]);
    const tz1 = hz * (0.66 + 0.24 * taper[3]);

    const q010 = Vec3.init(tx0, y_top, tz0);
    const q110 = Vec3.init(tx1, y_top, tz0);
    const q111 = Vec3.init(tx1, y_top, tz1);
    const q011 = Vec3.init(tx0, y_top, tz1);

    try m.addQuad(p001, p101, q111, q011, side);
    try m.addQuad(p100, p000, q010, q110, side);
    try m.addQuad(p101, p100, q110, q111, side);
    try m.addQuad(p000, p001, q011, q010, side);
    try m.addQuad(q011, q111, q110, q010, top);
}

fn addRod3(m: *CadMesh, p0: Vec3, p1: Vec3, radius: f32, s: Surf) !void {
    const d = p1.sub(p0);
    const len = d.len();
    if (len < 1e-4) return;
    const fwd = d.mul(1.0 / len);
    var u_ax = fwd.cross(Vec3.init(0, 1, 0));
    if (u_ax.dot(u_ax) < 1e-6) u_ax = fwd.cross(Vec3.init(1, 0, 0));
    u_ax = u_ax.norm();
    const v_ax = u_ax.cross(fwd).norm();
    const ub = len / @max(s.u_scale, 0.05);
    const c_ang = [3]f32{ 1.0, -0.5, -0.5 };
    const s_ang = [3]f32{ 0.0, 0.8660254, -0.8660254 };
    for (0..3) |k| {
        const kn = (k + 1) % 3;
        const n0 = u_ax.mul(c_ang[k]).add(v_ax.mul(s_ang[k]));
        const n1 = u_ax.mul(c_ang[kn]).add(v_ax.mul(s_ang[kn]));
        try m.addQuadUV(
            p0.add(n1.mul(radius)),
            p0.add(n0.mul(radius)),
            p1.add(n0.mul(radius)),
            p1.add(n1.mul(radius)),
            0.0,
            ub,
            s,
        );
    }
}

fn addTube4(m: *CadMesh, p0: Vec3, p1: Vec3, radius: f32, s: Surf) !void {
    const d = p1.sub(p0);
    const len = d.len();
    if (len < 1e-4) return;
    const fwd = d.mul(1.0 / len);
    var u_ax = fwd.cross(Vec3.init(0, 1, 0));
    if (u_ax.dot(u_ax) < 1e-6) u_ax = fwd.cross(Vec3.init(1, 0, 0));
    u_ax = u_ax.norm();
    const v_ax = u_ax.cross(fwd).norm();
    const ub = len / @max(s.u_scale, 0.05);
    const c_ang = [4]f32{ 1.0, 0.0, -1.0, 0.0 };
    const s_ang = [4]f32{ 0.0, 1.0, 0.0, -1.0 };
    for (0..4) |k| {
        const kn = (k + 1) % 4;
        const n0 = u_ax.mul(c_ang[k]).add(v_ax.mul(s_ang[k]));
        const n1 = u_ax.mul(c_ang[kn]).add(v_ax.mul(s_ang[kn]));
        try m.addSmoothQuad(
            p0.add(n1.mul(radius)),
            p0.add(n0.mul(radius)),
            p1.add(n0.mul(radius)),
            p1.add(n1.mul(radius)),
            n1,
            n0,
            0.0,
            ub,
            s,
        );
    }
}

fn addCable4(m: *CadMesh, p0: Vec3, p1: Vec3, sag: f32, lat_drape: Vec3, radius: f32, steps: usize, s: Surf) !void {
    if (steps < 2) return;
    var buf: [24]Vec3 = undefined;
    const n_pts = @min(steps + 1, buf.len);
    for (0..n_pts) |k| {
        const t = @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(n_pts - 1));
        const arc = 4.0 * t * (1.0 - t);
        var pt = p0.add(p1.sub(p0).mul(t)).add(lat_drape.mul(arc));
        pt.y -= sag * arc;
        buf[k] = pt;
    }
    for (0..n_pts - 1) |k| {
        try addTube4(m, buf[k], buf[k + 1], radius, s);
    }
}

fn addFlangedPipe(
    comptime segs: usize,
    m: *CadMesh,
    pts: []const Vec3,
    radius: f32,
    flange_every: usize,
    pipe_s: Surf,
    flange_s: Surf,
) !void {
    if (pts.len < 2) return;
    const ring: [segs][2]f32 = switch (segs) {
        8 => .{
            .{ 1.0, 0.0 },
            .{ 0.70710678, 0.70710678 },
            .{ 0.0, 1.0 },
            .{ -0.70710678, 0.70710678 },
            .{ -1.0, 0.0 },
            .{ -0.70710678, -0.70710678 },
            .{ 0.0, -1.0 },
            .{ 0.70710678, -0.70710678 },
        },
        6 => .{
            .{ 1.0, 0.0 },
            .{ 0.5, 0.8660254 },
            .{ -0.5, 0.8660254 },
            .{ -1.0, 0.0 },
            .{ -0.5, -0.8660254 },
            .{ 0.5, -0.8660254 },
        },
        else => @compileError("addFlangedPipe supports segs = 6 or 8"),
    };
    var u_acc: f32 = 0.0;

    for (0..pts.len - 1) |si| {
        const p0 = pts[si];
        const p1 = pts[si + 1];
        const d = p1.sub(p0);
        const len = d.len();
        if (len < 1e-4) continue;
        const fwd = d.mul(1.0 / len);
        var u_ax = fwd.cross(Vec3.init(0, 1, 0));
        if (u_ax.dot(u_ax) < 1e-6) u_ax = fwd.cross(Vec3.init(1, 0, 0));
        u_ax = u_ax.norm();
        const v_ax = u_ax.cross(fwd).norm();
        const du = len / @max(pipe_s.u_scale, 0.05);

        for (0..segs) |k| {
            const kn = (k + 1) % segs;
            const n0 = u_ax.mul(ring[k][0]).add(v_ax.mul(ring[k][1]));
            const n1 = u_ax.mul(ring[kn][0]).add(v_ax.mul(ring[kn][1]));
            try m.addSmoothQuad(
                p0.add(n1.mul(radius)),
                p0.add(n0.mul(radius)),
                p1.add(n0.mul(radius)),
                p1.add(n1.mul(radius)),
                n1,
                n0,
                u_acc,
                u_acc + du,
                pipe_s,
            );
        }

        if (flange_every > 0 and (si % flange_every == 0)) {
            const fm = p0.add(fwd.mul(len * 0.5));
            const fr = radius * 1.24;
            const fw = std.math.clamp(radius * 0.34, 0.08, @min(len * 0.24, 0.24));
            const f0 = fm.sub(fwd.mul(fw * 0.5));
            const f1 = fm.add(fwd.mul(fw * 0.5));
            for (0..segs) |k| {
                const kn = (k + 1) % segs;
                const n0 = u_ax.mul(ring[k][0]).add(v_ax.mul(ring[k][1]));
                const n1 = u_ax.mul(ring[kn][0]).add(v_ax.mul(ring[kn][1]));
                try m.addQuad(f0.add(n0.mul(fr)), f1.add(n0.mul(fr)), f1.add(n1.mul(fr)), f0.add(n1.mul(fr)), flange_s);
                try m.addQuad(f0.add(n1.mul(radius)), f0.add(n0.mul(radius)), f0.add(n0.mul(fr)), f0.add(n1.mul(fr)), flange_s);
                try m.addQuad(f1.add(n0.mul(radius)), f1.add(n1.mul(radius)), f1.add(n1.mul(fr)), f1.add(n0.mul(fr)), flange_s);
            }
        }
        u_acc += du;
    }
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

fn addChamferCapBox(m: *CadMesh, center: Vec3, half: Vec3, bevel: f32, side: Surf, top: Surf) !void {
    const b = @min(bevel, @min(half.x, @min(half.y, half.z)) * 0.42);
    if (b < 0.002) return addBox5(m, center, half, side, top);
    const x0 = center.x - half.x;
    const x1 = center.x + half.x;
    const z0 = center.z - half.z;
    const z1 = center.z + half.z;
    const y0 = center.y - half.y;
    const ym = center.y + half.y - b;
    const y1 = center.y + half.y;
    const ix0 = x0 + b;
    const ix1 = x1 - b;
    const iz0 = z0 + b;
    const iz1 = z1 - b;
    var bev_s = top;
    bev_s.edge = @min(1.0, top.edge + 0.22);

    const b00 = Vec3.init(x0, y0, z0);
    const b10 = Vec3.init(x1, y0, z0);
    const b11 = Vec3.init(x1, y0, z1);
    const b01 = Vec3.init(x0, y0, z1);

    const m00 = Vec3.init(x0, ym, z0);
    const m10 = Vec3.init(x1, ym, z0);
    const m11 = Vec3.init(x1, ym, z1);
    const m01 = Vec3.init(x0, ym, z1);

    const t00 = Vec3.init(ix0, y1, iz0);
    const t10 = Vec3.init(ix1, y1, iz0);
    const t11 = Vec3.init(ix1, y1, iz1);
    const t01 = Vec3.init(ix0, y1, iz1);

    try m.addQuad(b01, b11, m11, m01, side);
    try m.addQuad(b10, b00, m00, m10, side);
    try m.addQuad(b11, b10, m10, m11, side);
    try m.addQuad(b00, b01, m01, m00, side);
    try m.addQuad(m01, m11, t11, t01, bev_s);
    try m.addQuad(m10, m00, t00, t10, bev_s);
    try m.addQuad(m11, m10, t10, t11, bev_s);
    try m.addQuad(m00, m01, t01, t00, bev_s);
    try m.addQuad(t01, t11, t10, t00, top);
}

fn addTrapezoidButtress(
    m: *CadMesh,
    half_w: f32,
    y_bot: f32,
    y_top: f32,
    z_back: f32,
    z_bot_out: f32,
    z_top_out: f32,
    side: Surf,
    top: Surf,
) !void {
    if (y_top <= y_bot + 0.05) return;
    const bl_o = Vec3.init(half_w, y_bot, z_bot_out);
    const br_o = Vec3.init(-half_w, y_bot, z_bot_out);
    const tl_o = Vec3.init(half_w, y_top, z_top_out);
    const tr_o = Vec3.init(-half_w, y_top, z_top_out);
    const bl_b = Vec3.init(half_w, y_bot, z_back);
    const br_b = Vec3.init(-half_w, y_bot, z_back);
    const tl_b = Vec3.init(half_w, y_top, z_back);
    const tr_b = Vec3.init(-half_w, y_top, z_back);

    try m.addQuad(bl_o, br_o, tr_o, tl_o, side);
    try m.addQuad(bl_b, bl_o, tl_o, tl_b, side);
    try m.addQuad(br_o, br_b, tr_b, tr_o, side);
    try m.addQuad(tr_b, tl_b, tl_o, tr_o, top);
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
            return .{
                x2 * cy_ + z2 * sy_,
                y2,
                -x2 * sy_ + z2 * cy_,
            };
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
