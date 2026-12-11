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

const dragon_pit = Vec2{ .x = 98.0, .y = 48.0 };
const baron_pit = Vec2{ .x = 48.0, .y = 98.0 };
const dragon_crane = Vec2{ .x = 104.8, .y = 41.8 };
const baron_crane = Vec2{ .x = 41.2, .y = 104.2 };

const s_plinth_side: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 2.0, .ao = 0.94 };
const s_plinth_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 2.4, .ao = 0.95 };
const s_plinth_bev: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 2.0, .ao = 0.96, .edge = 0.78 };
const s_wall_outer: Surf = .{ .mat = .clay, .band = .ruin_concrete, .u_scale = 2.2, .ao = 0.94 };
const s_wall_dark: Surf = .{ .mat = .stone, .band = .ruin_concrete, .u_scale = 2.1, .ao = 0.90 };
const s_wall_cap: Surf = .{ .mat = .clay, .band = .concrete_curb, .u_scale = 1.9, .ao = 0.97, .edge = 0.68 };
const s_slab_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 2.2, .ao = 0.96, .edge = 0.64 };
const s_slab_edge: Surf = .{ .mat = .stone, .band = .ruin_concrete, .u_scale = 1.6, .ao = 0.88, .edge = 0.44 };
const s_deck_top: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 2.3, .ao = 0.95 };
const s_rubble: Surf = .{ .mat = .stone, .band = .ruin_concrete, .u_scale = 1.4, .ao = 0.88, .edge = 0.66 };
const s_rubble_lt: Surf = .{ .mat = .clay, .band = .concrete_panel, .u_scale = 1.6, .ao = 0.94, .edge = 0.72 };
const s_flute: Surf = .{ .mat = .bough, .band = .fluted_steel, .u_scale = 1.4, .ao = 0.88, .metal_override = 0.48 };
const s_steel: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 1.2, .ao = 0.90 };
const s_steel_dk: Surf = .{ .mat = .soot, .band = .structural_steel, .u_scale = 1.2, .ao = 0.86 };
const s_pipe: Surf = .{ .mat = .hemp, .band = .industrial_pipe, .u_scale = 1.5, .ao = 0.90 };
const s_pipe_dk: Surf = .{ .mat = .bough, .band = .industrial_pipe, .u_scale = 1.4, .ao = 0.86, .metal_override = 0.56 };
const s_tech: Surf = .{ .mat = .lacquer, .band = .tech_panel, .u_scale = 1.5, .ao = 0.84 };
const s_tech_mid: Surf = .{ .mat = .soot, .band = .tech_panel, .u_scale = 1.5, .ao = 0.86 };
const s_rebar: Surf = .{ .mat = .soot, .band = .structural_steel, .u_scale = 0.8, .ao = 0.84, .edge = 0.62 };
const s_rebar_lt: Surf = .{ .mat = .hemp, .band = .structural_steel, .u_scale = 0.8, .ao = 0.82, .edge = 0.64 };
const s_cable: Surf = .{ .mat = .soot, .band = null, .ao = 0.82, .rough_override = 0.42, .metal_override = 0.28 };

const ShearFace = struct {
    vert_idx: usize,
    sim_mid: Vec2,
    y_lo: f32,
    y_hi: f32,
    out_dir: Vec3,
    side_dir: Vec3,
    width: f32,
    forward_drop: bool,
};

const BreachSpan = struct {
    start_seg: usize,
    end_seg: usize,
    len_segs: usize,
    face_a: ?ShearFace = null,
    face_b: ?ShearFace = null,
};

const AeroMountKind = enum {
    lander_rocket,
    launch_rocket,
    satellite,
    rooftop_solar,
};

const AeroMount = struct {
    pos: Vec2,
    sym: Vec2,
    r_thick: f32,
    clear_r: f32,
    is_red: bool,
    kind: AeroMountKind,
};

pub fn buildRuinIsland(gpa: std.mem.Allocator, m: *CadMesh, loop: contour.Loop, is_pit: bool, cfg: params.MapArch) !void {
    const n = loop.pts.len;
    if (n < 3) return;

    const c_seed = hash1(loop.centroid.x * 0.17, loop.centroid.y * 0.23, cfg.seed);
    const c_seed2 = hash1(loop.centroid.x * 0.41 + 3.1, loop.centroid.y * 0.29 - 1.7, cfg.seed +% 19);
    const arch_id: u8 = if (is_pit) 3 else @intCast(hashU32(loop.centroid, cfg.seed) % 3);

    const xz0 = try gpa.alloc(Vec2, n);
    defer gpa.free(xz0);
    var min_floor: f32 = 1e9;
    var avg_floor: f32 = 0;
    for (loop.pts, 0..) |p, idx| {
        xz0[idx] = chunker.simToXZ(p);
        const fy = T.floor(p);
        min_floor = @min(min_floor, fy);
        avg_floor += fy;
    }
    avg_floor /= @as(f32, @floatFromInt(n));

    const y_plinth = avg_floor + @max(cfg.ruin_plinth_h * 0.78, 0.34);
    try buildGroundedPlinth(gpa, m, loop.pts, xz0, min_floor - 0.72, avg_floor, y_plinth);

    const mount_opt = classifyAeroMount(loop, is_pit, cfg);

    const in1 = try contour.offsetLoopClean(gpa, loop.pts, 0.28);
    defer gpa.free(in1);
    const st1 = contour.loopStats(in1);
    if (in1.len < 3 or st1.area < 1.55) {
        try buildCompactRuin(gpa, m, loop.pts, loop.centroid, avg_floor, y_plinth, c_seed, c_seed2, cfg);
        if (mount_opt) |mount| try addAeroMount(m, mount, y_plinth, cfg);
        return;
    }

    const base_thick = std.math.clamp(cfg.ruin_core_inset - 0.28, 0.44, 0.78);
    const shell_t: f32 = switch (arch_id) {
        3 => @min(base_thick + 0.10, 0.82),
        1 => @min(base_thick + 0.06, 0.76),
        else => base_thick,
    };

    const in_shell = try contour.offsetLoop(gpa, in1, shell_t);
    defer gpa.free(in_shell);
    const in_deck = try contour.offsetLoopClean(gpa, in1, shell_t - 0.05);
    defer gpa.free(in_deck);

    const hollow_ok = in1.len >= 6 and
        in_deck.len >= 3 and
        contour.loopStats(in_shell).area > 2.6 and
        contour.loopStats(in_deck).area > 2.1 and
        allDeepInside(in_shell, -0.38);

    if (!hollow_ok) {
        try buildCompactRuin(gpa, m, in1, loop.centroid, avg_floor, y_plinth, c_seed, c_seed2, cfg);
        if (mount_opt) |mount| try addAeroMount(m, mount, y_plinth, cfg);
        return;
    }

    try buildHollowRuin(gpa, m, loop, in1, in_shell, in_deck, avg_floor, y_plinth, arch_id, c_seed, c_seed2, mount_opt, cfg);
}

pub fn addRebarCage(m: *CadMesh, origin: Vec3, out_dir: Vec3, side_dir: Vec3, width: f32, height: f32, seed: f32) !void {
    const fwd = if (out_dir.dot(out_dir) > 1e-8) out_dir.norm() else Vec3.init(1, 0, 0);
    var s_raw = side_dir.sub(fwd.mul(side_dir.dot(fwd)));
    if (s_raw.dot(s_raw) < 1e-6) s_raw = anyPerp(fwd);
    const side = s_raw.norm();

    const w = std.math.clamp(width, 0.22, 3.2);
    const h = std.math.clamp(height, 0.24, 3.8);

    if (@abs(fwd.y) >= 0.70) {
        const depth_ax = fwd.cross(side).norm();
        const n_cols: usize = @intFromFloat(std.math.clamp(@floor(w / 0.36), 3.0, 4.0));
        const n_planes: usize = if (h >= 0.38) 2 else 1;
        var tie_lo: [2]Vec3 = undefined;
        var tie_hi: [2]Vec3 = undefined;
        var have_tie: [2]bool = .{ false, false };

        for (0..n_planes) |ri| {
            const rf: f32 = if (n_planes == 1) 0.0 else (@as(f32, @floatFromInt(ri)) - 0.5) * (h * 0.58);
            var first_a: Vec3 = origin;
            var last_a: Vec3 = origin;
            var first_b: Vec3 = origin;
            var last_b: Vec3 = origin;
            var any_in_plane = false;

            for (0..n_cols) |ci| {
                const r0 = hash1(@as(f32, @floatFromInt(ci)) * 1.7 + seed * 11.3, @as(f32, @floatFromInt(ri)) * 3.1, 101);
                const r1 = hash1(@as(f32, @floatFromInt(ci)) * 2.9 + seed * 7.1, @as(f32, @floatFromInt(ri)) * 5.3, 211);
                if (n_cols >= 4 and r0 < 0.14) continue;
                const t_c = if (n_cols == 1) 0.0 else (@as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(n_cols - 1)) - 0.5);
                const sf = t_c * (w * 0.86) + (r1 - 0.5) * 0.05;
                const p_base = origin.add(side.mul(sf)).add(depth_ax.mul(rf)).sub(fwd.mul(0.08));
                const len_main = 0.32 + 0.46 * r0;
                const lean = side.mul((r1 - 0.5) * 0.14).add(depth_ax.mul((r0 - 0.5) * 0.10));
                const p_mid = p_base.add(fwd.mul(len_main)).add(lean);
                const rod_s = if ((ci + ri) % 3 == 0) s_rebar_lt else s_rebar;
                try addTriRod(m, p_base, p_mid, 0.019, rod_s);
                if (r1 > 0.52) {
                    const p_tip = p_mid.add(fwd.mul(0.14 + 0.14 * r1)).add(side.mul((r0 - 0.5) * 0.24)).add(depth_ax.mul((r1 - 0.5) * 0.14));
                    try addTriRod(m, p_mid, p_tip, 0.015, rod_s);
                }
                const ta = p_base.add(fwd.mul(0.16));
                const tb = p_base.add(fwd.mul(@min(len_main * 0.72, 0.36)));
                if (!any_in_plane) {
                    first_a = ta;
                    first_b = tb;
                    any_in_plane = true;
                }
                last_a = ta;
                last_b = tb;
            }
            if (any_in_plane and first_a.dist(last_a) > 0.18) {
                try addTriRod(m, first_a, last_a, 0.014, s_rebar);
                try addTriRod(m, first_b, last_b, 0.013, s_rebar_lt);
                tie_lo[ri] = first_b;
                tie_hi[ri] = last_b;
                have_tie[ri] = true;
            }
        }
        if (have_tie[0] and have_tie[1]) {
            try addTriRod(m, lerp3(tie_lo[0], tie_hi[0], 0.32), lerp3(tie_lo[1], tie_hi[1], 0.32), 0.013, s_rebar);
            try addTriRod(m, lerp3(tie_lo[0], tie_hi[0], 0.74), lerp3(tie_lo[1], tie_hi[1], 0.74), 0.013, s_rebar_lt);
        }
        return;
    }

    var up = fwd.cross(side);
    if (up.dot(up) < 1e-6) up = Vec3.init(0, 1, 0) else up = up.norm();
    if (up.y < 0.0) up = up.mul(-1.0);

    const n_planes: usize = if (w >= 0.34) 2 else 1;
    const n_rows: usize = if (h >= 1.35) 4 else 3;
    const reach_scale = std.math.clamp(h * 0.58, 0.62, 1.20);

    var plane_x: [2]f32 = .{ 0, 0 };
    if (n_planes == 2) {
        plane_x[0] = -w * 0.36;
        plane_x[1] = w * 0.36;
    }

    var row_y: [4]f32 = .{ 0, 0, 0, 0 };
    for (0..n_rows) |ri| {
        const tr = 0.16 + 0.78 * (@as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(n_rows - 1)));
        row_y[ri] = h * tr;
    }

    var global_max_out: f32 = 0;
    for (0..n_planes) |pi| {
        var plane_max_out: f32 = 0;
        var row_reach: [4]f32 = .{ 0, 0, 0, 0 };
        for (0..n_rows) |ri| {
            const h_a = hash1(@as(f32, @floatFromInt(pi * 11 + ri * 17)) + seed * 19.7, seed * 3.3, 307);
            const h_b = hash1(@as(f32, @floatFromInt(pi * 7 + ri * 13)) + seed * 7.9, seed * 8.1, 419);
            if (n_rows >= 4 and ri > 0 and ri + 1 < n_rows and h_a < 0.12) continue;

            const tr = @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(n_rows - 1));
            const shear_taper: f32 = 0.68 + 0.44 * tr;
            const protrude = (0.38 + 0.56 * h_a) * reach_scale * shear_taper;
            row_reach[ri] = protrude;
            plane_max_out = @max(plane_max_out, protrude);
            global_max_out = @max(global_max_out, protrude);

            const sf = plane_x[pi] + (h_b - 0.5) * 0.03;
            const uf = row_y[ri] + (h_a - 0.5) * 0.04;
            const p_in = origin.add(side.mul(sf)).add(up.mul(uf)).sub(fwd.mul(0.08));
            const p_mid = origin.add(side.mul(sf + (h_b - 0.5) * 0.06)).add(up.mul(uf - 0.03 * h_b)).add(fwd.mul(protrude));
            const rod_s = if ((pi + ri) % 3 == 0) s_rebar_lt else s_rebar;
            try addTriRod(m, p_in, p_mid, 0.020, rod_s);

            if (h_b > 0.54) {
                const tip_len = 0.18 + 0.22 * h_b;
                const droop = -(0.06 + 0.18 * h_a);
                const splay = (h_b - 0.72) * 0.26;
                const p_tip = p_mid.add(fwd.mul(tip_len)).add(up.mul(droop)).add(side.mul(splay));
                try addTriRod(m, p_mid, p_tip, 0.016, rod_s);
            }
        }

        const stations = [3]f32{ 0.18 * reach_scale, 0.44 * reach_scale, 0.70 * reach_scale };
        const n_stat: usize = if (pi == 0 and plane_max_out > 0.74 * reach_scale) 3 else 2;
        for (0..n_stat) |si| {
            const dist_out = stations[si];
            if (plane_max_out < dist_out + 0.04) continue;
            const h_v = hash1(seed * 5.7 + @as(f32, @floatFromInt(pi * 5 + si * 7)) * 3.1, width, 509);
            var y_bot = row_y[n_rows - 1];
            var any_row = false;
            for (0..n_rows) |ri| {
                if (row_reach[ri] >= dist_out - 0.04) {
                    y_bot = @min(y_bot, row_y[ri]);
                    any_row = true;
                }
            }
            if (!any_row) continue;
            const y_top = row_y[n_rows - 1] + 0.14 + 0.26 * h_v;
            const pv0 = origin.add(fwd.mul(dist_out)).add(side.mul(plane_x[pi])).add(up.mul(y_bot - 0.05));
            const pv1 = origin.add(fwd.mul(dist_out + (h_v - 0.5) * 0.07)).add(side.mul(plane_x[pi] + (h_v - 0.5) * 0.05)).add(up.mul(y_top));
            try addTriRod(m, pv0, pv1, 0.015, if ((si + pi) % 2 == 0) s_rebar else s_rebar_lt);
        }
    }

    if (n_planes == 2) {
        const tie_dist = [2]f32{ 0.22 * reach_scale, 0.44 * reach_scale };
        const tie_row = [2]usize{ n_rows - 1, 1 };
        for (0..2) |ti| {
            if (global_max_out > tie_dist[ti] + 0.05) {
                const p_l = origin.add(fwd.mul(tie_dist[ti])).add(up.mul(row_y[tie_row[ti]])).add(side.mul(plane_x[0] - 0.03));
                const p_r = origin.add(fwd.mul(tie_dist[ti])).add(up.mul(row_y[tie_row[ti]])).add(side.mul(plane_x[1] + 0.03));
                try addTriRod(m, p_l, p_r, 0.015, s_rebar);
            }
        }
    }
}

pub fn addCableBundle(m: *CadMesh, p0: Vec3, p1: Vec3, count: usize, sag: f32, spread: f32, seed: f32) !void {
    const n_cables = std.math.clamp(count, 1, 6);
    const span = p0.dist(p1);
    if (span < 0.25) return;

    const dir = p1.sub(p0).mul(1.0 / span);
    var right = dir.cross(Vec3.init(0, 1, 0));
    if (right.dot(right) < 1e-6) right = Vec3.init(1, 0, 0) else right = right.norm();
    const up = Vec3.init(0, 1, 0);
    const steps: usize = if (span > 6.5) 6 else if (span > 2.6) 5 else 4;

    try addTriRod(m, p0.sub(dir.mul(0.08)), p0.add(dir.mul(0.12)), std.math.clamp(spread * 0.42, 0.07, 0.14), s_steel_dk);
    try addTriRod(m, p1.sub(dir.mul(0.12)), p1.add(dir.mul(0.08)), std.math.clamp(spread * 0.42, 0.07, 0.14), s_steel_dk);

    for (0..n_cables) |ci| {
        const h_a = hash1(@as(f32, @floatFromInt(ci)) * 3.7 + seed * 13.1, span, 613);
        const h_b = hash1(@as(f32, @floatFromInt(ci)) * 5.9 + seed * 17.3, sag, 719);
        const f_idx = if (n_cables == 1) 0.5 else @as(f32, @floatFromInt(ci)) / @as(f32, @floatFromInt(n_cables - 1));
        const tc = f_idx - 0.5;

        const off0 = right.mul(tc * spread + (h_a - 0.5) * spread * 0.36).add(up.mul((0.5 - f_idx) * spread * 0.65 + (h_b - 0.5) * spread * 0.28));
        const off1 = right.mul(-tc * spread * 0.42 + (h_b - 0.5) * spread * 0.52).add(up.mul((0.5 - f_idx) * spread * 0.55 + (h_a - 0.5) * spread * 0.30));
        const q0 = p0.add(off0);
        const q1 = p1.add(off1);

        const c_sag = sag * (0.68 + 0.64 * f_idx + 0.24 * h_a);
        const c_sway = (h_b - 0.5) * spread * 0.95;
        const c_rad = 0.032 + 0.017 * h_b;
        try addCableStrand(m, q0, q1, right, c_sag, c_sway, c_rad, steps, s_cable);
    }
}

fn buildGroundedPlinth(
    gpa: std.mem.Allocator,
    m: *CadMesh,
    pts: []const Vec2,
    xz0: []const Vec2,
    y_bot: f32,
    avg_floor: f32,
    y_plinth: f32,
) !void {
    const v_start = m.verts.items.len;
    const bev: f32 = 0.08;
    const y_lip = y_plinth - bev;

    const in_bev = try contour.offsetLoop(gpa, pts, bev);
    defer gpa.free(in_bev);
    const in_bev_clean = try contour.offsetLoopClean(gpa, pts, bev);
    defer gpa.free(in_bev_clean);

    if (y_lip > y_bot + 0.12 and in_bev_clean.len >= 3 and contour.loopStats(in_bev_clean).area > 0.75) {
        const h_plinth = @max(y_lip - y_bot, 0.35);
        var pl_side_s = s_plinth_side;
        if (h_plinth < 1.85) {
            pl_side_s.v_sub = .{ 1.0 - std.math.clamp(h_plinth / 2.40, 0.16, 1.0), 1.0 };
        }
        const v_sp = @max(pl_side_s.v_sub[1] - pl_side_s.v_sub[0], 0.05);
        const u_sc_pl = @max(4.0 * (h_plinth / v_sp), 4.0);
        var u_acc: f32 = 0;
        const n = pts.len;
        for (0..n) |idx| {
            const nxt = (idx + 1) % n;
            const seg_len = pts[idx].dist(pts[nxt]);
            if (seg_len < 1e-4) continue;
            const du = seg_len / u_sc_pl;

            const a0 = chunker.simToWorld(pts[idx], y_bot);
            const b0 = chunker.simToWorld(pts[nxt], y_bot);
            const a1 = chunker.simToWorld(pts[idx], y_lip);
            const b1 = chunker.simToWorld(pts[nxt], y_lip);
            try m.addQuadUV(a0, b0, b1, a1, u_acc, u_acc + du, pl_side_s);

            const edge_o = pts[nxt].sub(pts[idx]);
            const edge_i = in_bev[nxt].sub(in_bev[idx]);
            const ia1 = chunker.simToWorld(in_bev[idx], y_plinth);
            const ib1 = chunker.simToWorld(in_bev[nxt], y_plinth);
            if (edge_o.dot(edge_i) > 0.005) {
                try m.addQuadUV(a1, b1, ib1, ia1, u_acc, u_acc + du, s_plinth_bev);
            } else {
                const im = chunker.simToWorld(in_bev[idx].lerp(in_bev[nxt], 0.5), y_plinth);
                const vb = s_plinth_bev.vBounds();
                try m.addTri(a1, b1, im, .{ u_acc, vb[1] }, .{ u_acc + du, vb[1] }, .{ u_acc + du * 0.5, vb[0] }, s_plinth_bev);
            }
            u_acc += du;
        }
        const xz_bev = try gpa.alloc(Vec2, in_bev_clean.len);
        defer gpa.free(xz_bev);
        for (in_bev_clean, 0..) |p, idx| xz_bev[idx] = chunker.simToXZ(p);
        try addPolyCapTop(gpa, m, xz_bev, y_plinth, s_plinth_top);
    } else {
        try ops.addExtrudePoly(gpa, m, xz0, y_bot, y_plinth, s_plinth_side, s_plinth_top);
    }

    m.applyGroundAO(v_start, avg_floor, 0.42, 0.62);
}

fn buildHollowRuin(
    gpa: std.mem.Allocator,
    m: *CadMesh,
    loop: contour.Loop,
    in1: []const Vec2,
    in_shell: []const Vec2,
    in_deck: []const Vec2,
    avg_floor: f32,
    y_plinth: f32,
    arch_id: u8,
    c_seed: f32,
    c_seed2: f32,
    mount_opt: ?AeroMount,
    cfg: params.MapArch,
) !void {
    const n1 = in1.len;
    const h_lo: f32 = switch (arch_id) {
        3 => cfg.pit_ring_h * 0.72,
        0 => cfg.ruin_wall_h_min * 0.94,
        1 => cfg.ruin_wall_h_min * 0.88,
        else => cfg.ruin_wall_h_min * 0.92,
    };
    const h_hi: f32 = switch (arch_id) {
        3 => cfg.pit_ring_h * 1.18,
        0 => cfg.ruin_wall_h_max * 1.10,
        1 => cfg.ruin_wall_h_max * 1.00,
        else => cfg.ruin_wall_h_max * 1.05,
    };

    const y_deck = avg_floor + @max(cfg.ruin_plinth_h * 0.86, 0.48);

    const seg_lens = try gpa.alloc(f32, n1);
    defer gpa.free(seg_lens);
    var total_perim: f32 = 0;
    for (0..n1) |idx| {
        const sl = in1[idx].dist(in1[(idx + 1) % n1]);
        seg_lens[idx] = sl;
        total_perim += sl;
    }

    const y_a = try gpa.alloc(f32, n1);
    defer gpa.free(y_a);
    const y_b = try gpa.alloc(f32, n1);
    defer gpa.free(y_b);
    const is_breach = try gpa.alloc(bool, n1);
    defer gpa.free(is_breach);
    @memset(is_breach, false);

    const phase_off: usize = @intFromFloat(@floor(c_seed * @as(f32, @floatFromInt(n1))));
    for (0..n1) |idx| {
        const bay_id = ((idx + phase_off) % n1) / 2;
        const bh = hash1(@as(f32, @floatFromInt(bay_id)) * 3.17 + c_seed * 19.0, c_seed2 * 9.3, cfg.seed +% 31);
        const seg_step = (hash1(@as(f32, @floatFromInt(idx)) * 2.41, c_seed * 13.7, cfg.seed +% 67) - 0.5) * 0.42;
        const ang = @as(f32, @floatFromInt(idx)) * std.math.tau / @as(f32, @floatFromInt(n1)) + c_seed * std.math.tau;
        const bias = 0.48 + 0.40 * @sin(ang);
        const h_raw = h_lo + (h_hi - h_lo) * std.math.clamp(bias * 0.52 + bh * 0.58, 0.0, 1.0) + seg_step;
        const h_val = @max(h_raw, (y_deck - avg_floor) + 0.65);
        y_a[idx] = avg_floor + h_val;
        y_b[idx] = avg_floor + h_val;
    }

    var breaches: [4]BreachSpan = undefined;
    var n_breaches: usize = 0;

    const pit_crane_pt = if (loop.centroid.dist(dragon_pit) < loop.centroid.dist(baron_pit)) dragon_crane else baron_crane;
    const pit_center_pt = if (loop.centroid.dist(dragon_pit) < loop.centroid.dist(baron_pit)) dragon_pit else baron_pit;

    const breach_scale = std.math.clamp(cfg.ruin_breach_chance, 0.0, 1.0);
    if (n1 >= 6 and breach_scale > 0.08) {
        const pref_ang = -0.85 + (c_seed - 0.5) * 2.2;
        const pref_dir = Vec2.fromAngle(pref_ang);
        var anchor_seg: usize = phase_off % n1;
        var best_dot: f32 = -2.0;
        for (0..n1) |idx| {
            const nxt = (idx + 1) % n1;
            const n_out = contour.leftNormal(in1[idx], in1[nxt]).mul(-1.0);
            if (arch_id == 3 and in1[idx].dist(pit_crane_pt) < 4.2) continue;
            const d_p = n_out.dot(pref_dir);
            if (d_p > best_dot) {
                best_dot = d_p;
                anchor_seg = idx;
            }
        }

        const n_slots: usize = switch (arch_id) {
            2 => if (n1 >= 11) 3 else 2,
            3 => if (n1 >= 12) 3 else 2,
            0 => if (n1 >= 9) 2 else 1,
            else => if (n1 >= 9) 2 else 1,
        };

        const target_frac: f32 = switch (arch_id) {
            0 => (0.44 + 0.11 * c_seed2) * (0.45 + 0.55 * breach_scale),
            1 => (0.37 + 0.10 * c_seed2) * (0.45 + 0.55 * breach_scale),
            2 => (0.46 + 0.10 * c_seed2) * (0.45 + 0.55 * breach_scale),
            else => (0.28 + 0.10 * c_seed2) * (0.45 + 0.55 * breach_scale),
        };
        const total_target_m = total_perim * target_frac;

        for (0..n_slots) |bi| {
            const start_seg = (anchor_seg + (bi * n1) / @max(n_slots, 1)) % n1;
            const slot_weight: f32 = if (n_slots == 2 and (arch_id == 0 or arch_id == 1))
                (if (bi == 0) 0.62 else 0.38)
            else
                (1.0 / @as(f32, @floatFromInt(n_slots)));
            const slot_target_m = total_target_m * slot_weight;

            var span_segs: usize = 0;
            var acc_m: f32 = 0;
            const max_span = @max(@as(usize, 1), n1 / 2);
            while (span_segs < max_span) {
                const seg = (start_seg + span_segs) % n1;
                const ahead1 = (seg + 1) % n1;
                const ahead2 = (seg + 2) % n1;
                const behind1 = (start_seg + n1 - 1) % n1;
                if (is_breach[seg] or is_breach[ahead1] or is_breach[ahead2]) break;
                if (span_segs == 0 and is_breach[behind1]) break;
                if (arch_id == 3 and in1[seg].dist(pit_crane_pt) < 3.6) break;

                acc_m += seg_lens[seg];
                span_segs += 1;
                if (acc_m >= slot_target_m) break;
            }
            if (span_segs == 0) continue;

            const b_rand = hash1(@as(f32, @floatFromInt(bi)) * 5.1, c_seed * 13.7, cfg.seed +% 89);
            for (0..span_segs) |k| {
                const seg = (start_seg + k) % n1;
                is_breach[seg] = true;
                const sj = hash1(@as(f32, @floatFromInt(seg)) * 3.7, b_rand, 97);
                const is_edge = (k == 0 or k + 1 == span_segs) and span_segs >= 3;
                const sill_h: f32 = if (arch_id == 3)
                    @max(cfg.ruin_plinth_h + 0.58, h_lo * (if (is_edge) @as(f32, 0.72) else @as(f32, 0.54)) + 0.26 * sj)
                else if (is_edge)
                    0.66 + 0.26 * sj
                else
                    0.44 + 0.20 * sj;

                const y_sill = @max(y_plinth + 0.03, avg_floor + sill_h);
                y_a[seg] = y_sill;
                y_b[seg] = y_sill;
            }

            const prev_seg = (start_seg + n1 - 1) % n1;
            const next_seg = (start_seg + span_segs) % n1;
            const end_seg = (start_seg + span_segs - 1) % n1;
            if (!is_breach[prev_seg]) {
                y_b[prev_seg] = @max(y_a[start_seg] + 0.62, y_a[prev_seg] - (0.38 + 0.36 * b_rand));
            }
            if (!is_breach[next_seg]) {
                y_a[next_seg] = @max(y_b[end_seg] + 0.62, y_b[next_seg] - (0.36 + 0.34 * (1.0 - b_rand)));
            }

            if (n_breaches < breaches.len) {
                breaches[n_breaches] = .{
                    .start_seg = start_seg,
                    .end_seg = end_seg,
                    .len_segs = span_segs,
                };
                n_breaches += 1;
            }
        }
    }

    var shear_faces: [20]ShearFace = undefined;
    var n_shears: usize = 0;
    var u_acc: f32 = 0;
    var u_flute_acc: f32 = 0;

    for (0..n1) |idx| {
        const nxt = (idx + 1) % n1;
        const seg_len = seg_lens[idx];
        if (seg_len < 1e-4) continue;
        const h_seg_avg = @max((y_a[idx] + y_b[idx]) * 0.5 - (y_plinth - 0.06), 0.35);
        const du_flute = seg_len / 1.8;

        const a0 = chunker.simToWorld(in1[idx], y_plinth - 0.06);
        const b0 = chunker.simToWorld(in1[nxt], y_plinth - 0.06);
        const a1 = chunker.simToWorld(in1[idx], y_a[idx]);
        const b1 = chunker.simToWorld(in1[nxt], y_b[idx]);

        const y_in_bot = @min(y_deck - 0.08, y_plinth - 0.04);
        const ia0 = chunker.simToWorld(in_shell[idx], y_in_bot);
        const ib0 = chunker.simToWorld(in_shell[nxt], y_in_bot);
        const ia1 = chunker.simToWorld(in_shell[idx], y_a[idx]);
        const ib1 = chunker.simToWorld(in_shell[nxt], y_b[idx]);

        const bay_dark = ((idx / 2) & 1) == 1;
        var outer_s = if (is_breach[idx]) s_wall_dark else if (bay_dark and arch_id != 3) s_wall_dark else s_wall_outer;
        if (h_seg_avg < 1.85) {
            outer_s.v_sub = .{ 1.0 - std.math.clamp(h_seg_avg / 2.40, 0.16, 1.0), 1.0 };
        }
        const h_eff_w = h_seg_avg / @max(outer_s.v_sub[1] - outer_s.v_sub[0], 0.05);
        const du = seg_len / @max(4.0 * h_eff_w, 4.0);
        const inner_s = if (is_breach[idx]) s_wall_dark else s_flute;
        const cap_s = if (is_breach[idx]) s_slab_edge else s_wall_cap;

        try m.addQuadUV(a0, b0, b1, a1, u_acc, u_acc + du, outer_s);

        const edge_o = in1[nxt].sub(in1[idx]);
        const edge_i = in_shell[nxt].sub(in_shell[idx]);
        if (edge_o.dot(edge_i) > 0.015) {
            const in_ua = if (is_breach[idx]) u_acc else u_flute_acc;
            const in_ub = if (is_breach[idx]) u_acc + du else u_flute_acc + du_flute;
            try m.addQuadUV(ib0, ia0, ia1, ib1, in_ua, in_ub, inner_s);
            try m.addQuadUV(a1, b1, ib1, ia1, u_acc, u_acc + du, cap_s);
        } else {
            const im_sim = in_shell[idx].lerp(in_shell[nxt], 0.5);
            const im_top = chunker.simToWorld(im_sim, (y_a[idx] + y_b[idx]) * 0.5);
            const vb = cap_s.vBounds();
            try m.addTri(a1, b1, im_top, .{ u_acc, vb[1] }, .{ u_acc + du, vb[1] }, .{ u_acc + du * 0.5, vb[0] }, cap_s);
        }
        u_flute_acc += du_flute;

        const prev = (idx + n1 - 1) % n1;
        const y_prev = y_b[prev];
        const y_cur = y_a[idx];
        const dh = y_prev - y_cur;
        if (@abs(dh) > 0.035) {
            const y_lo = @min(y_prev, y_cur) - 0.025;
            const y_hi = @max(y_prev, y_cur);
            const ob = chunker.simToWorld(in1[idx], y_lo);
            const ot = chunker.simToWorld(in1[idx], y_hi);
            const ib = chunker.simToWorld(in_shell[idx], y_lo);
            const it = chunker.simToWorld(in_shell[idx], y_hi);

            if (dh > 0.0) {
                try m.addQuad(ob, ib, it, ot, s_slab_edge);
            } else {
                try m.addQuad(ib, ob, ot, it, s_slab_edge);
            }

            if (@abs(dh) > 0.58 and n_shears < shear_faces.len) {
                const side_vec = ib.sub(ob);
                const side_len = side_vec.len();
                if (side_len > 0.22) {
                    const side_n = side_vec.mul(1.0 / side_len);
                    const up_v = Vec3.init(0, 1, 0);
                    const out_v = if (dh > 0.0) side_n.cross(up_v).norm() else up_v.cross(side_n).norm();
                    const sf: ShearFace = .{
                        .vert_idx = idx,
                        .sim_mid = in1[idx].lerp(in_shell[idx], 0.5),
                        .y_lo = y_lo + 0.025,
                        .y_hi = y_hi,
                        .out_dir = out_v,
                        .side_dir = side_n,
                        .width = side_len,
                        .forward_drop = dh > 0.0,
                    };
                    shear_faces[n_shears] = sf;
                    n_shears += 1;

                    for (breaches[0..n_breaches]) |*br| {
                        if (idx == br.start_seg and dh > 0.0) br.face_a = sf;
                        if (idx == (br.end_seg + 1) % n1 and dh < 0.0) br.face_b = sf;
                    }
                }
            }
        }
        u_acc += du;
    }

    const xz_deck = try gpa.alloc(Vec2, in_deck.len);
    defer gpa.free(xz_deck);
    for (in_deck, 0..) |p, idx| xz_deck[idx] = chunker.simToXZ(p);
    try addPolyCapTop(gpa, m, xz_deck, y_deck, s_deck_top);

    try addVariableWallMassing(m, in1, y_a, y_b, is_breach, arch_id, pit_crane_pt, y_plinth, c_seed, mount_opt);

    if (cfg.ruin_rubble_density > 0.05) {
        try addBreachAndShoulderRubble(m, in1, in_shell, is_breach, breaches[0..n_breaches], avg_floor, y_plinth, y_deck, c_seed, cfg);
    }

    const anchor_opt = findInteriorAnchor(in_deck, loop.centroid);

    if (mount_opt) |mount| {
        try addAeroMount(m, mount, y_deck, cfg);
    }

    switch (arch_id) {
        0 => try buildArchetypeFactoryHall(m, in1, in_shell, y_a, y_b, is_breach, breaches[0..n_breaches], shear_faces[0..n_shears], anchor_opt, avg_floor, y_deck, c_seed, c_seed2, mount_opt, cfg),
        1 => try buildArchetypeConduitBunker(m, in1, in_shell, y_a, y_b, is_breach, breaches[0..n_breaches], shear_faces[0..n_shears], anchor_opt, avg_floor, y_plinth, y_deck, c_seed, c_seed2, mount_opt, cfg),
        2 => try buildArchetypeViaductCableRuin(m, in1, in_shell, y_a, y_b, is_breach, breaches[0..n_breaches], shear_faces[0..n_shears], anchor_opt, avg_floor, y_plinth, y_deck, c_seed, c_seed2, mount_opt, cfg),
        else => try buildArchetypePitFortification(m, in1, in_shell, y_a, y_b, is_breach, breaches[0..n_breaches], shear_faces[0..n_shears], pit_center_pt, pit_crane_pt, avg_floor, y_plinth, y_deck, c_seed, cfg),
    }

    if (cfg.ruin_rebar_density > 0.20) {
        var crest_done: usize = 0;
        const max_crest: usize = if (arch_id == 2) 2 else 1;
        for (0..n1) |idx| {
            if (crest_done >= max_crest) break;
            if (is_breach[idx]) continue;
            const nxt = (idx + 1) % n1;
            const slen = seg_lens[idx];
            if (slen < 1.15) continue;
            const hr = hash1(@as(f32, @floatFromInt(idx)) * 4.7, c_seed * 23.1, cfg.seed +% 131);
            if (hr > cfg.ruin_rebar_density * 0.48) continue;
            const mid_sim = in1[idx].lerp(in1[nxt], 0.5).lerp(in_shell[idx].lerp(in_shell[nxt], 0.5), 0.5);
            if (arch_id == 3 and mid_sim.dist(pit_crane_pt) < 3.5) continue;
            const tang = simDirToWorld(in1[nxt].sub(in1[idx])).norm();
            const top_y = (y_a[idx] + y_b[idx]) * 0.5;
            try addRebarCage(m, chunker.simToWorld(mid_sim, top_y), Vec3.init(0, 1, 0), tang, @min(slen * 0.62, 1.45), 0.44, hr + c_seed);
            crest_done += 1;
        }
    }
}

fn addVariableWallMassing(
    m: *CadMesh,
    in1: []const Vec2,
    y_a: []const f32,
    y_b: []const f32,
    is_breach: []const bool,
    arch_id: u8,
    pit_crane_pt: Vec2,
    y_plinth: f32,
    c_seed: f32,
    mount_opt: ?AeroMount,
) !void {
    const n1 = in1.len;
    var bastions_added: usize = 0;
    var buttresses_added: usize = 0;

    for (0..n1) |idx| {
        if (is_breach[idx]) continue;
        const nxt = (idx + 1) % n1;
        const slen = in1[idx].dist(in1[nxt]);
        if (slen < 0.95) continue;

        const mid_sim = in1[idx].lerp(in1[nxt], 0.5);
        if (arch_id == 3 and mid_sim.dist(pit_crane_pt) < 3.6) continue;

        const n_in = contour.leftNormal(in1[idx], in1[nxt]);
        const n_out = n_in.mul(-1.0);
        const tang = in1[nxt].sub(in1[idx]).norm();
        const y_top = (y_a[idx] + y_b[idx]) * 0.5;
        if (y_top < y_plinth + 0.85) continue;

        const hm = hash1(@as(f32, @floatFromInt(idx)) * 3.7, c_seed * 17.1, 907);

        if (bastions_added < 3 and slen >= 1.25 and hm < 0.42) {
            const depth: f32 = 1.05 + 0.27 * hm;
            const probe_in = mid_sim.add(n_in.mul(depth * 0.80));
            const c_sim = mid_sim.add(n_in.mul(depth * 0.5 - 0.22));
            if (T.wall(probe_in) < -0.45 and !blocksMountPt(mount_opt, c_sim, -0.35)) {
                const bw = std.math.clamp(slen * 0.82, 1.05, 2.65);
                const bh = (y_top + 0.28) - (y_plinth - 0.04);
                const ax_x = simDirToWorld(tang).norm();
                const ax_y = Vec3.init(0, 1, 0);
                const ax_z = ax_x.cross(ax_y).norm();
                const pos = chunker.simToWorld(c_sim, y_plinth - 0.04 + bh * 0.5);
                try addGroundedBlock(m, pos, ax_x, ax_y, ax_z, Vec3.init(bw * 0.5, bh * 0.5, depth * 0.5), s_wall_outer, s_wall_cap);
                try addGroundedBlock(
                    m,
                    pos.add(Vec3.init(0, bh * 0.5 + 0.11, 0)),
                    ax_x,
                    ax_y,
                    ax_z,
                    Vec3.init(bw * 0.36, 0.12, depth * 0.38),
                    s_wall_cap,
                    s_slab_top,
                );
                bastions_added += 1;
                continue;
            }
        }

        if (buttresses_added < 6 and hm > 0.46 and arch_id != 3) {
            const r_bot = chunker.simToWorld(mid_sim.add(n_out.mul(0.30)), y_plinth - 0.06);
            const r_top = chunker.simToWorld(mid_sim.add(n_out.mul(0.06)), y_top - 0.10);
            try ops.addBeam(m, r_bot, r_top, 0.56, 0.44, Vec3.init(0, 1, 0), s_wall_cap);
            buttresses_added += 1;
        }
    }
}

fn buildArchetypeFactoryHall(
    m: *CadMesh,
    in1: []const Vec2,
    in_shell: []const Vec2,
    y_a: []const f32,
    y_b: []const f32,
    is_breach: []const bool,
    breaches: []const BreachSpan,
    shears: []const ShearFace,
    anchor_opt: ?Vec2,
    avg_floor: f32,
    y_deck: f32,
    c_seed: f32,
    c_seed2: f32,
    mount_opt: ?AeroMount,
    cfg: params.MapArch,
) !void {
    const n1 = in1.len;

    var beam_mids: [4]Vec3 = undefined;
    var beam_dirs: [4]Vec3 = undefined;
    var n_beams_placed: usize = 0;

    if (cfg.ruin_beam_density > 0.08) {
        const want_beams: usize = @min(@as(usize, 4), @max(@as(usize, 2), @as(usize, @intFromFloat(@round(cfg.ruin_beam_density * 3.8)))));
        const start_i: usize = @intFromFloat(@floor(c_seed * @as(f32, @floatFromInt(n1))));
        var step: usize = 0;
        while (step < n1 and n_beams_placed < want_beams) : (step += 1) {
            const ia = (start_i + step * 2) % n1;
            const ib = (ia + n1 / 2) % n1;
            if (is_breach[ia] and is_breach[ib]) continue;
            const pa = in_shell[ia];
            const pb = in_shell[ib];
            const span = pa.dist(pb);
            if (span < 1.9 or span > 11.8) continue;
            if (!isSpanInside(pa, pb, -0.32)) continue;
            if (blocksMountSeg(mount_opt, pa, pb, 0.0)) continue;

            const mid_w = chunker.simToWorld(pa.lerp(pb, 0.5), y_deck);
            var too_close = false;
            for (beam_mids[0..n_beams_placed]) |prev_m| {
                const dx = prev_m.x - mid_w.x;
                const dz = prev_m.z - mid_w.z;
                if (dx * dx + dz * dz < 1.35 * 1.35) {
                    too_close = true;
                    break;
                }
            }
            if (too_close) continue;

            const ha = @min(y_a[ia], y_b[ia]);
            const hb = @min(y_a[ib], y_b[ib]);
            const high_end = @max(ha, hb);
            const both_stand = !is_breach[ia] and !is_breach[ib];
            const y_rafter = @max(y_deck + 1.10, @min(ha, hb) - 0.22);
            const collapsed = (!both_stand) or ((n_beams_placed == want_beams - 1) and (c_seed2 > 0.30));

            const p0 = chunker.simToWorld(pa, if (!is_breach[ia]) @max(y_deck + 1.15, ha - 0.24) else y_deck + 0.18);
            const p1 = chunker.simToWorld(pb, if (!collapsed) y_rafter else if (!is_breach[ib] and is_breach[ia]) @max(y_deck + 1.15, high_end - 0.24) else y_deck + 0.16);

            try ops.addIBeam(m, p0, p1, 0.26, 0.34, 0.046, Vec3.init(0, 1, 0), s_steel);
            if (!is_breach[ia]) {
                try ops.addBeam(m, chunker.simToWorld(pa, y_deck - 0.05), p0, 0.20, 0.24, Vec3.init(1, 0, 0), s_steel_dk);
            }
            if (!is_breach[ib] and !collapsed) {
                try ops.addBeam(m, chunker.simToWorld(pb, y_deck - 0.05), p1, 0.20, 0.24, Vec3.init(1, 0, 0), s_steel_dk);
            }

            beam_mids[n_beams_placed] = lerp3(p0, p1, 0.5);
            beam_dirs[n_beams_placed] = p1.sub(p0).norm();
            n_beams_placed += 1;
        }

        if (n_beams_placed >= 2) {
            for (0..n_beams_placed - 1) |bi| {
                const d_m = beam_mids[bi].dist(beam_mids[bi + 1]);
                if (d_m > 1.0 and d_m < 5.8) {
                    const offset_t = beam_dirs[bi].mul(0.60);
                    try ops.addBeam(m, beam_mids[bi].add(offset_t), beam_mids[bi + 1].add(offset_t), 0.14, 0.16, Vec3.init(0, 1, 0), s_steel_dk);
                    try ops.addBeam(m, beam_mids[bi].sub(offset_t), beam_mids[bi + 1].sub(offset_t), 0.14, 0.16, Vec3.init(0, 1, 0), s_steel_dk);
                }
            }
        }
    }

    if (cfg.ruin_slab_density > 0.10 and anchor_opt != null) {
        const anchor = anchor_opt.?;
        const max_slabs: usize = if (cfg.ruin_slab_density > 0.50) 2 else 1;
        var slabs_done: usize = 0;
        var last_slab_wall: ?Vec2 = null;

        for (0..n1) |idx| {
            if (slabs_done >= max_slabs) break;
            const si = (idx + @as(usize, @intFromFloat(@floor(c_seed2 * @as(f32, @floatFromInt(n1)))))) % n1;
            if (is_breach[si]) continue;
            const wall_h = y_a[si];
            if (wall_h < y_deck + 1.15) continue;

            const p_wall = in1[si].lerp(in_shell[si], 0.50);
            if (last_slab_wall) |lw| {
                if (p_wall.dist(lw) < 3.2) continue;
            }
            const to_in = anchor.sub(p_wall);
            const dist_in = to_in.len();
            if (dist_in < 1.8 or dist_in > 7.2) continue;

            const slab_len = std.math.clamp(dist_in * 0.96, 2.5, 4.4);
            const dir2 = to_in.mul(1.0 / dist_in);
            const p_low_sim = p_wall.add(dir2.mul(slab_len));
            if (T.wall(p_low_sim) > -0.40 or !isSpanInside(p_wall, p_low_sim, -0.32)) continue;
            if (blocksMountSeg(mount_opt, p_wall, p_low_sim, 0.0)) continue;

            const tilt_deg: f32 = 15.0 + 12.0 * hash1(@as(f32, @floatFromInt(si)), c_seed, 809);
            const drop_y = std.math.clamp(slab_len * @tan(tilt_deg * std.math.pi / 180.0), 0.78, wall_h - y_deck - 0.10);
            const y_hi_s = @min(wall_h - 0.06, y_deck + drop_y + 0.16);
            const y_lo_s = @max(y_deck + 0.12, y_hi_s - drop_y);

            const p_hi_w = chunker.simToWorld(p_wall, y_hi_s);
            const p_lo_w = chunker.simToWorld(p_low_sim, y_lo_s);
            const slab_w = std.math.clamp(1.85 + 0.95 * hash1(c_seed2, @as(f32, @floatFromInt(si)), 823), 1.80, 2.85);

            const side2 = Vec2.init(-dir2.y, dir2.x);
            const mid_sim = p_wall.lerp(p_low_sim, 0.55);
            if (T.wall(mid_sim.add(side2.mul(slab_w * 0.46))) > -0.22) continue;
            if (T.wall(mid_sim.sub(side2.mul(slab_w * 0.46))) > -0.22) continue;

            try addPrecastRoofSlab(m, p_hi_w, p_lo_w, slab_w, 0.24, cfg.ruin_rebar_density > 0.35, c_seed + @as(f32, @floatFromInt(slabs_done)) * 3.1);
            last_slab_wall = p_wall;
            slabs_done += 1;
        }
    }

    if (anchor_opt) |anc| {
        if (!blocksMountPt(mount_opt, anc, 0.0)) {
            const yaw = c_seed * std.math.tau;
            const w_anc = chunker.simToWorld(anc, y_deck);
            const v_mach = m.verts.items.len;
            try m.addBox(Vec3.init(0, 0.14, 0), Vec3.init(1.24, 0.14, 0.92), s_wall_dark, s_wall_cap);
            try m.addBox(Vec3.init(-0.36, 0.58, 0), Vec3.init(0.62, 0.34, 0.62), s_tech, s_steel_dk);
            try m.addBox(Vec3.init(-0.36, 0.58, 0.63), Vec3.init(0.46, 0.24, 0.03), s_flute, s_steel);
            try ops.addCylinder(m, Vec2.init(0.50, 0.0), 0.26, 1.04, 0.46, 0.42, 8, 0.05, s_flute, s_steel);
            try ops.addCylinder(m, Vec2.init(0.50, 0.0), 1.02, 1.28, 0.26, 0.24, 6, 0.03, s_tech_mid, s_steel_dk);
            try ops.addPipe(m, &.{
                Vec3.init(0.50, 0.76, 0.34),
                Vec3.init(0.50, 0.76, 0.80),
                Vec3.init(0.84, 0.48, 0.80),
            }, 0.14, 5, 2, s_pipe);
            m.transformRange(v_mach, w_anc, yaw);
            m.applyGroundAO(v_mach, y_deck, 0.35, 0.72);
        }
        try addInteriorMicroProps(m, anc, y_deck, 0, c_seed, c_seed2, mount_opt, cfg);
    }

    try addBreachRebarAndCables(m, breaches, shears, avg_floor, y_deck, anchor_opt, 4, c_seed, mount_opt, cfg);
}

fn buildArchetypeConduitBunker(
    m: *CadMesh,
    in1: []const Vec2,
    in_shell: []const Vec2,
    y_a: []const f32,
    y_b: []const f32,
    is_breach: []const bool,
    breaches: []const BreachSpan,
    shears: []const ShearFace,
    anchor_opt: ?Vec2,
    avg_floor: f32,
    y_plinth: f32,
    y_deck: f32,
    c_seed: f32,
    c_seed2: f32,
    mount_opt: ?AeroMount,
    cfg: params.MapArch,
) !void {
    const n1 = in1.len;
    _ = y_plinth;

    var best_seg: ?usize = null;
    var best_h: f32 = 0;
    for (0..n1) |idx| {
        if (is_breach[idx]) continue;
        const nxt = (idx + 1) % n1;
        const slen = in_shell[idx].dist(in_shell[nxt]);
        if (slen < 1.7) continue;
        const h_val = @min(y_a[idx], y_b[idx]);
        if (h_val > best_h) {
            best_h = h_val;
            best_seg = idx;
        }
    }
    if (best_seg) |bs| {
        const nxt = (bs + 1) % n1;
        const p_mid = in_shell[bs].lerp(in_shell[nxt], 0.5);
        const n_in = contour.leftNormal(in1[bs], in1[nxt]);
        const tang = in1[nxt].sub(in1[bs]).norm();
        const yaw = std.math.atan2(tang.y, tang.x);
        const hatch_h = std.math.clamp(best_h - y_deck - 0.26, 1.05, 1.80);
        const hatch_w: f32 = 1.42;
        const pos = chunker.simToWorld(p_mid.add(n_in.mul(0.06)), y_deck);

        const v_h = m.verts.items.len;
        try m.addBox(Vec3.init(0, hatch_h + 0.14, -0.05), Vec3.init(hatch_w * 0.64, 0.16, 0.24), s_wall_cap, s_wall_cap);
        try m.addBox(Vec3.init(-hatch_w * 0.54, hatch_h * 0.5, -0.03), Vec3.init(0.16, hatch_h * 0.52, 0.22), s_steel_dk, s_steel);
        try m.addBox(Vec3.init(hatch_w * 0.54, hatch_h * 0.5, -0.03), Vec3.init(0.16, hatch_h * 0.52, 0.22), s_steel_dk, s_steel);
        try m.addBox(Vec3.init(0, hatch_h * 0.5, 0.04), Vec3.init(hatch_w * 0.44, hatch_h * 0.48, 0.10), s_tech, s_tech);
        try m.addBox(Vec3.init(0, hatch_h * 0.34, -0.04), Vec3.init(hatch_w * 0.42, 0.07, 0.05), s_steel, s_steel);
        try m.addBox(Vec3.init(0, hatch_h * 0.68, -0.04), Vec3.init(hatch_w * 0.42, 0.07, 0.05), s_steel, s_steel);
        try m.addBox(Vec3.init(0, 0.07, -0.18), Vec3.init(hatch_w * 0.60, 0.07, 0.20), s_wall_dark, s_wall_cap);
        try m.addBox(Vec3.init(hatch_w * 0.78, hatch_h * 0.46, -0.08), Vec3.init(0.15, 0.26, 0.12), s_tech_mid, s_steel);
        m.transformRange(v_h, pos, yaw);
    }

    if (cfg.ruin_pipe_density > 0.08) {
        const n_pipes: usize = if (cfg.ruin_pipe_density > 0.60 and c_seed > 0.30) 3 else 2;
        const exit_seg: usize = if (breaches.len > 0)
            (breaches[0].start_seg + breaches[0].len_segs / 2) % n1
        else
            @as(usize, @intFromFloat(@floor(c_seed * @as(f32, @floatFromInt(n1))))) % n1;
        const entry_seg: usize = (exit_seg + n1 / 2) % n1;

        const p_start = in_shell[entry_seg];
        const p_end = in1[exit_seg].lerp(in_shell[exit_seg], 0.24);
        const p_mid = anchor_opt orelse p_start.lerp(p_end, 0.5);

        if (p_start.dist(p_end) > 1.8 and isSpanInside(p_start, p_mid, -0.30) and isSpanInside(p_mid, p_end, -0.22) and
            !blocksMountSeg(mount_opt, p_start, p_mid, 0.0) and !blocksMountSeg(mount_opt, p_mid, p_end, 0.0))
        {
            const run_dir = p_end.sub(p_start).norm();
            const lat = Vec2.init(-run_dir.y, run_dir.x);
            const spacing: f32 = 0.62;

            for (0..n_pipes) |pi| {
                const tf: f32 = @as(f32, @floatFromInt(pi)) - @as(f32, @floatFromInt(n_pipes - 1)) * 0.5;
                const off = lat.mul(tf * spacing);
                const rad: f32 = if (pi == 0) 0.28 else 0.22;
                const y_run = y_deck + 0.38 + @as(f32, @floatFromInt(pi & 1)) * 0.16;

                const s0 = p_start.add(off.mul(0.75));
                const s1 = p_start.lerp(p_mid, 0.55).add(off);
                const s2 = p_mid.lerp(p_end, 0.45).add(off);
                const s3 = p_end.add(off.mul(0.85));

                const pts = [4]Vec3{
                    chunker.simToWorld(s0, y_run + 0.20),
                    chunker.simToWorld(s1, y_run),
                    chunker.simToWorld(s2, y_run - 0.04),
                    chunker.simToWorld(s3, y_run - 0.14),
                };
                try ops.addPipe(m, &pts, rad, 5, 2, if ((pi & 1) == 0) s_pipe else s_pipe_dk);
            }

            const yaw_sad = std.math.atan2(run_dir.y, run_dir.x);
            const sad_w = @as(f32, @floatFromInt(n_pipes)) * spacing * 0.55 + 0.26;
            for ([_]f32{ 0.32, 0.68 }) |t_sad| {
                const sp = p_start.lerp(p_mid, t_sad * 1.1).lerp(p_mid.lerp(p_end, t_sad * 0.9), 0.5);
                if (T.wall(sp) > -0.35) continue;
                const v_s = m.verts.items.len;
                try m.addBox(Vec3.init(0, 0.19, 0), Vec3.init(0.24, 0.19, sad_w), s_wall_dark, s_wall_cap);
                try m.addBox(Vec3.init(0, 0.39, 0), Vec3.init(0.28, 0.04, sad_w * 0.92), s_steel_dk, s_steel);
                m.transformRange(v_s, chunker.simToWorld(sp, y_deck - 0.02), yaw_sad);
            }
        }
    }

    if (cfg.ruin_slab_density > 0.30 and anchor_opt != null and c_seed2 > 0.32) {
        const si: usize = @intFromFloat(@floor(c_seed * @as(f32, @floatFromInt(n1))));
        const idx = si % n1;
        if (!is_breach[idx] and y_a[idx] > y_deck + 1.1) {
            const p_w = in_shell[idx];
            const dir2 = anchor_opt.?.sub(p_w).norm();
            const p_lo = p_w.add(dir2.mul(2.35));
            if (T.wall(p_lo) < -0.45 and !blocksMountSeg(mount_opt, p_w, p_lo, 0.0)) {
                try addPrecastRoofSlab(m, chunker.simToWorld(p_w, y_a[idx] - 0.22), chunker.simToWorld(p_lo, y_deck + 0.12), 1.75, 0.22, true, c_seed2);
            }
        }
    }

    if (anchor_opt) |anc| {
        try addInteriorMicroProps(m, anc, y_deck, 1, c_seed, c_seed2, mount_opt, cfg);
    }

    try addBreachRebarAndCables(m, breaches, shears, avg_floor, y_deck, anchor_opt, 5, c_seed + 1.7, mount_opt, cfg);
}

fn buildArchetypeViaductCableRuin(
    m: *CadMesh,
    in1: []const Vec2,
    in_shell: []const Vec2,
    y_a: []const f32,
    y_b: []const f32,
    is_breach: []const bool,
    breaches: []const BreachSpan,
    shears: []const ShearFace,
    anchor_opt: ?Vec2,
    avg_floor: f32,
    y_plinth: f32,
    y_deck: f32,
    c_seed: f32,
    c_seed2: f32,
    mount_opt: ?AeroMount,
    cfg: params.MapArch,
) !void {
    const n1 = in1.len;

    for (0..n1) |idx| {
        if (is_breach[idx] or (idx % 2 != 0)) continue;
        const nxt = (idx + 1) % n1;
        if (in1[idx].dist(in1[nxt]) < 0.85) continue;
        const mid_sim = in1[idx].lerp(in1[nxt], 0.5);
        const mid_in = in_shell[idx].lerp(in_shell[nxt], 0.5);
        const n_out_sim = contour.leftNormal(in1[idx], in1[nxt]).mul(-1.0);
        const y_top = (y_a[idx] + y_b[idx]) * 0.5;
        const cap_o = chunker.simToWorld(mid_sim.add(n_out_sim.mul(0.24)), y_top + 0.08);
        const cap_i = chunker.simToWorld(mid_in.sub(n_out_sim.mul(0.20)), y_top + 0.08);
        try ops.addBeam(m, cap_o, cap_i, 0.72, 0.26, Vec3.init(0, 1, 0), s_wall_cap);
        const p0 = chunker.simToWorld(mid_sim.add(n_out_sim.mul(0.18)), y_plinth - 0.04);
        const p1 = chunker.simToWorld(mid_sim.add(n_out_sim.mul(0.18)), y_top + 0.08);
        try ops.addBeam(m, p0, p1, 0.52, 0.34, simDirToWorld(n_out_sim).norm(), s_wall_cap);
    }

    if (cfg.ruin_beam_density > 0.10) {
        var stubs: usize = 0;
        for (shears) |sf| {
            if (stubs >= 3) break;
            if (sf.y_hi - sf.y_lo < 0.80) continue;
            const hr = hash1(sf.sim_mid.x, sf.sim_mid.y, cfg.seed +% 193);
            if (hr > cfg.ruin_beam_density) continue;
            const y_g = sf.y_hi - 0.32;
            const g0 = chunker.simToWorld(sf.sim_mid, y_g).sub(sf.out_dir.mul(0.15));
            const g1 = chunker.simToWorld(sf.sim_mid, y_g - 0.16 - 0.22 * hr).add(sf.out_dir.mul(1.05 + 0.65 * hr));
            const g1_sim = Vec2.init(g1.x, -g1.z);
            if (T.wall(g1_sim) > 0.18) continue;
            try ops.addIBeam(m, g0, g1, 0.26, 0.32, 0.045, Vec3.init(0, 1, 0), s_steel);
            stubs += 1;
        }
    }

    if (anchor_opt) |anc| {
        const n_plates: usize = if (cfg.ruin_slab_density > 0.40) 3 else 2;
        for (0..n_plates) |pi| {
            const ang = c_seed * std.math.tau + @as(f32, @floatFromInt(pi)) * 2.15;
            const r_off: f32 = if (pi == 0) 0.15 else 1.25 + 0.55 * @as(f32, @floatFromInt(pi));
            const p_c = anc.add(Vec2.fromAngle(ang).mul(r_off));
            if (T.wall(p_c) > -0.55) continue;
            const dir2 = Vec2.fromAngle(ang + 0.65);
            const p_a = p_c.sub(dir2.mul(1.25));
            const p_b = p_c.add(dir2.mul(1.25));
            if (T.wall(p_a) > -0.30 or T.wall(p_b) > -0.30) continue;
            if (blocksMountSeg(mount_opt, p_a, p_b, 0.0)) continue;
            const tilt_y = 0.36 + 0.44 * hash1(@as(f32, @floatFromInt(pi)) * 3.1, c_seed2, 227);
            try addPrecastRoofSlab(
                m,
                chunker.simToWorld(p_a, y_deck + tilt_y),
                chunker.simToWorld(p_b, y_deck + 0.08),
                1.55 + 0.55 * hash1(c_seed, @as(f32, @floatFromInt(pi)), 239),
                0.20,
                pi == 0 and cfg.ruin_rebar_density > 0.30,
                c_seed + @as(f32, @floatFromInt(pi)) * 4.3,
            );
        }
        if (cfg.ruin_rubble_density > 0.15 and !blocksMountPt(mount_opt, anc, 0.0)) {
            try addSculpturalRubble(m, chunker.simToWorld(anc, y_deck), Vec3.init(1, 0, 0), Vec3.init(0, 0, 1), 1.40, 3, true, c_seed2 * 9.7);
        }
        try addInteriorMicroProps(m, anc, y_deck, 2, c_seed, c_seed2, mount_opt, cfg);
    }

    try addBreachRebarAndCables(m, breaches, shears, avg_floor, y_deck, anchor_opt, 6, c_seed + 3.9, mount_opt, cfg);

    if (cfg.ruin_cable_density > 0.25 and anchor_opt != null and shears.len > 0) {
        const sf = shears[0];
        const p_top = chunker.simToWorld(sf.sim_mid, sf.y_hi - 0.36).add(sf.out_dir.mul(0.20));
        const p_spill_sim = sf.sim_mid.lerp(anchor_opt.?, 0.62);
        if (T.wall(p_spill_sim) < -0.35 and !blocksMountSeg(mount_opt, sf.sim_mid, p_spill_sim, 0.0)) {
            const p_bot = chunker.simToWorld(p_spill_sim, y_deck + 0.10);
            if (p_top.dist(p_bot) > 1.2 and p_top.dist(p_bot) < 7.5) {
                try addCableBundle(m, p_top, p_bot, 5, 0.58, 0.30, c_seed2 + 5.1);
            }
        }
    }
}

fn buildArchetypePitFortification(
    m: *CadMesh,
    in1: []const Vec2,
    in_shell: []const Vec2,
    y_a: []const f32,
    y_b: []const f32,
    is_breach: []const bool,
    breaches: []const BreachSpan,
    shears: []const ShearFace,
    pit_center: Vec2,
    crane_pos: Vec2,
    avg_floor: f32,
    y_plinth: f32,
    y_deck: f32,
    c_seed: f32,
    cfg: params.MapArch,
) !void {
    const n1 = in1.len;
    var catwalk_pts: [16]Vec3 = undefined;
    var n_cat: usize = 0;

    for (0..n1) |idx| {
        const nxt = (idx + 1) % n1;
        const slen = in1[idx].dist(in1[nxt]);
        if (slen < 0.65) continue;

        const mid_sim = in1[idx].lerp(in1[nxt], 0.5);
        const n_out_sim = contour.leftNormal(in1[idx], in1[nxt]).mul(-1.0);
        const to_pit = pit_center.sub(mid_sim).norm();
        const pit_dot = n_out_sim.dot(to_pit);
        const y_top = (y_a[idx] + y_b[idx]) * 0.5;
        const near_crane = mid_sim.dist(crane_pos) < 3.5;

        if (pit_dot > 0.20) {
            const bleacher_h = y_plinth + 0.62;
            const out_off = n_out_sim.mul(0.22);
            const p0 = chunker.simToWorld(in1[idx].add(out_off), y_plinth + 0.28);
            const p1 = chunker.simToWorld(in1[nxt].add(out_off), y_plinth + 0.28);
            try ops.addBeam(m, p0, p1, 0.36, 0.58, Vec3.init(0, 1, 0), s_wall_cap);

            if (!is_breach[idx] and y_top > bleacher_h + 0.85) {
                const l0 = chunker.simToWorld(in1[idx].add(n_out_sim.mul(0.05)), (bleacher_h + y_top) * 0.5);
                const l1 = chunker.simToWorld(in1[nxt].add(n_out_sim.mul(0.05)), (bleacher_h + y_top) * 0.5);
                try ops.addBeam(m, l0, l1, 0.14, (y_top - bleacher_h) * 0.64, Vec3.init(0, 1, 0), s_flute);
                if ((idx & 1) == 0) {
                    const pil_b = chunker.simToWorld(in1[idx].add(n_out_sim.mul(0.10)), bleacher_h);
                    const pil_t = chunker.simToWorld(in1[idx].add(n_out_sim.mul(0.10)), y_top + 0.08);
                    try ops.addBeam(m, pil_b, pil_t, 0.24, 0.24, simDirToWorld(n_out_sim).norm(), s_steel_dk);
                }
            }

            if (n_cat < catwalk_pts.len and y_top > avg_floor + 1.95 and !is_breach[idx]) {
                catwalk_pts[n_cat] = chunker.simToWorld(mid_sim.add(n_out_sim.mul(0.18)), avg_floor + 1.62);
                n_cat += 1;
            }
        } else if (pit_dot < -0.12 and !is_breach[idx] and !near_crane) {
            if ((idx % 2) == 0 and y_top > y_plinth + 1.00) {
                const f_bot = chunker.simToWorld(mid_sim.add(n_out_sim.mul(0.32)), y_plinth - 0.06);
                const f_top = chunker.simToWorld(mid_sim.add(n_out_sim.mul(0.04)), y_top - 0.14);
                try ops.addBeam(m, f_bot, f_top, 0.56, 0.48, Vec3.init(0, 1, 0), s_wall_outer);
            }
        }

        if (!is_breach[idx] and !near_crane and (idx % 3 == 1) and slen > 1.0) {
            const c_a = chunker.simToWorld(in1[idx].lerp(in_shell[idx], 0.5), y_a[idx] + 0.12);
            const c_b = chunker.simToWorld(in1[nxt].lerp(in_shell[nxt], 0.5), y_b[idx] + 0.12);
            try ops.addBeam(m, c_a, c_b, 0.46, 0.22, Vec3.init(0, 1, 0), s_wall_cap);
        }
    }

    if (n_cat >= 2) {
        for (0..n_cat - 1) |ci| {
            const d = catwalk_pts[ci].dist(catwalk_pts[ci + 1]);
            if (d < 0.7 or d > 4.2) continue;
            try ops.addIBeam(m, catwalk_pts[ci], catwalk_pts[ci + 1], 0.26, 0.16, 0.032, Vec3.init(0, 1, 0), s_steel);
            try addTriRod(m, catwalk_pts[ci].add(Vec3.init(0, 0.46, 0)), catwalk_pts[ci + 1].add(Vec3.init(0, 0.46, 0)), 0.022, s_steel_dk);
            try addTriRod(m, catwalk_pts[ci], catwalk_pts[ci].add(Vec3.init(0, 0.48, 0)), 0.022, s_steel_dk);
            if (cfg.ruin_pipe_density > 0.15) {
                try ops.addPipe(m, &.{
                    catwalk_pts[ci].sub(Vec3.init(0, 0.34, 0)),
                    catwalk_pts[ci + 1].sub(Vec3.init(0, 0.34, 0)),
                }, 0.16, 5, 2, s_pipe_dk);
            }
        }
    }

    try addBreachRebarAndCables(m, breaches, shears, avg_floor, y_deck, null, 4, c_seed + 6.3, null, cfg);
}

fn buildCompactRuin(
    gpa: std.mem.Allocator,
    m: *CadMesh,
    pts: []const Vec2,
    centroid: Vec2,
    avg_floor: f32,
    y_plinth: f32,
    c_seed: f32,
    c_seed2: f32,
    cfg: params.MapArch,
) !void {
    const n = pts.len;
    if (n < 3) return;

    var p_far_a = pts[0];
    var p_far_b = pts[n / 2];
    var max_d2: f32 = -1;
    for (0..n) |ia| {
        for (ia + 1..n) |ib| {
            const d2 = pts[ia].sub(pts[ib]).dot(pts[ia].sub(pts[ib]));
            if (d2 > max_d2) {
                max_d2 = d2;
                p_far_a = pts[ia];
                p_far_b = pts[ib];
            }
        }
    }
    const span_len = @max(@sqrt(max_d2), 1.0);
    const maj_dir = p_far_b.sub(p_far_a).norm();
    const min_dir = Vec2.init(-maj_dir.y, maj_dir.x);
    const yaw = std.math.atan2(maj_dir.y, maj_dir.x);

    var min_w: f32 = 1e9;
    var max_w: f32 = -1e9;
    for (pts) |p| {
        const pr = p.sub(centroid).dot(min_dir);
        min_w = @min(min_w, pr);
        max_w = @max(max_w, pr);
    }
    const cross_w = std.math.clamp(max_w - min_w, 0.75, 4.2);

    const y_sill = y_plinth + 0.14 + 0.12 * c_seed;
    const xz = try gpa.alloc(Vec2, n);
    defer gpa.free(xz);
    for (pts, 0..) |p, idx| xz[idx] = chunker.simToXZ(p);
    try ops.addExtrudePoly(gpa, m, xz, y_plinth - 0.04, y_sill, s_wall_dark, s_deck_top);

    const pier_a_h = std.math.clamp(cfg.ruin_wall_h_min * (0.95 + 0.55 * c_seed2), 1.55, cfg.ruin_wall_h_max * 0.90);
    const y_pier_a = @max(avg_floor + pier_a_h, y_sill + 0.90);
    const pier_a_len = std.math.clamp(span_len * 0.32, 0.95, 2.75);
    const pier_w = std.math.clamp(cross_w * 0.68, 0.60, 1.95);
    const end_a_sim = p_far_a.lerp(centroid, 0.42);
    const safe_a = if (T.wall(end_a_sim) < -0.22) end_a_sim else centroid.add(maj_dir.mul(-span_len * 0.22));

    const v_pa = m.verts.items.len;
    try m.addBox(
        Vec3.init(0, (y_sill + y_pier_a) * 0.5, 0),
        Vec3.init(pier_a_len * 0.5, (y_pier_a - y_sill) * 0.5 + 0.04, pier_w * 0.5),
        s_wall_outer,
        s_wall_cap,
    );
    try m.addBox(
        Vec3.init(-pier_a_len * 0.14, y_pier_a + 0.14, 0),
        Vec3.init(pier_a_len * 0.34, 0.16, pier_w * 0.44),
        s_wall_cap,
        s_slab_top,
    );
    try m.addBox(
        Vec3.init(0.05, (y_sill + y_pier_a) * 0.5 - 0.08, 0),
        Vec3.init(pier_a_len * 0.32, (y_pier_a - y_sill) * 0.36, pier_w * 0.54),
        s_flute,
        s_steel_dk,
    );
    m.transformRange(v_pa, chunker.simToWorld(safe_a, 0.0), yaw);

    const end_b_sim = p_far_b.lerp(centroid, 0.38);
    const have_b = span_len > 4.2 and T.wall(end_b_sim) < -0.22;
    const y_pier_b = @max(y_sill + 0.65, avg_floor + cfg.ruin_wall_h_min * (0.68 + 0.36 * c_seed));
    if (have_b) {
        const pier_b_len = std.math.clamp(span_len * 0.24, 0.85, 2.05);
        const v_pb = m.verts.items.len;
        try m.addBox(
            Vec3.init(0, (y_sill + y_pier_b) * 0.5, 0),
            Vec3.init(pier_b_len * 0.5, (y_pier_b - y_sill) * 0.5 + 0.04, pier_w * 0.46),
            s_wall_dark,
            s_wall_cap,
        );
        m.transformRange(v_pb, chunker.simToWorld(end_b_sim, 0.0), yaw + 0.08);
    }

    const mid_breach_sim = if (have_b) safe_a.lerp(end_b_sim, 0.54) else centroid.add(maj_dir.mul(span_len * 0.22));
    if (cfg.ruin_slab_density > 0.15 and T.wall(mid_breach_sim) < -0.10) {
        const p_hi = chunker.simToWorld(safe_a.add(maj_dir.mul(pier_a_len * 0.22)), y_pier_a - 0.12);
        const p_lo = chunker.simToWorld(mid_breach_sim, y_sill + 0.10);
        try addPrecastRoofSlab(m, p_hi, p_lo, std.math.clamp(pier_w * 0.98, 0.85, 1.80), 0.18, cfg.ruin_rebar_density > 0.25, c_seed);
    }

    if (cfg.ruin_rebar_density > 0.15) {
        const shear_sim = safe_a.add(maj_dir.mul(pier_a_len * 0.50));
        try addRebarCage(
            m,
            chunker.simToWorld(shear_sim, y_sill + 0.08),
            simDirToWorld(maj_dir).norm(),
            simDirToWorld(min_dir).norm(),
            pier_w * 0.86,
            @max(y_pier_a - y_sill - 0.06, 0.55),
            c_seed + c_seed2,
        );
    }

    const box_sim = if (have_b) safe_a.lerp(end_b_sim, 0.65) else centroid.add(maj_dir.mul(span_len * 0.20));
    if (T.wall(box_sim) < -0.16) {
        const v_j = m.verts.items.len;
        try m.addBox(Vec3.init(0, 0.28, 0), Vec3.init(0.38, 0.28, 0.30), s_tech, s_steel_dk);
        try m.addBox(Vec3.init(0.18, 0.28, 0), Vec3.init(0.18, 0.16, 0.32), s_steel, s_steel);
        m.transformRange(v_j, chunker.simToWorld(box_sim, y_sill - 0.02), yaw + 0.14);

        const target_b = if (have_b) end_b_sim else box_sim;
        const target_y = if (have_b) y_pier_b - 0.24 else y_sill + 0.42;
        if (c_seed > 0.45 and cfg.ruin_beam_density > 0.15) {
            const b0 = chunker.simToWorld(safe_a, y_pier_a - 0.24);
            const b1 = chunker.simToWorld(target_b, target_y);
            try ops.addIBeam(m, b0, b1, 0.22, 0.26, 0.04, Vec3.init(0, 1, 0), s_steel);
        } else if (cfg.ruin_pipe_density > 0.15) {
            const pp0 = chunker.simToWorld(safe_a, y_sill + 0.42);
            const pp1 = chunker.simToWorld(target_b, y_sill + 0.34);
            try ops.addPipe(m, &.{ pp0, pp1 }, 0.18, 5, 2, s_pipe);
        }

        if (cfg.ruin_cable_density > 0.25) {
            const c0 = chunker.simToWorld(safe_a.add(maj_dir.mul(pier_a_len * 0.46)), y_pier_a - 0.30);
            const c1 = chunker.simToWorld(target_b, target_y);
            if (c0.dist(c1) > 0.70 and c0.dist(c1) < 8.5) {
                try addCableBundle(m, c0, c1, 3, 0.34, 0.18, c_seed2 * 5.3);
            }
        }
    }

    if (cfg.ruin_rubble_density > 0.18) {
        if (T.wall(mid_breach_sim) < -0.15) {
            try addSculpturalRubble(m, chunker.simToWorld(mid_breach_sim, y_sill), simDirToWorld(min_dir).norm(), simDirToWorld(maj_dir).norm(), 0.45, 2, true, c_seed * 4.3);
        }
        const p_edge = pts[0].lerp(pts[1 % n], 0.5);
        const n_out = contour.leftNormal(pts[0], pts[1 % n]).mul(-1.0);
        const tang = simDirToWorld(pts[1 % n].sub(pts[0])).norm();
        try addSculpturalRubble(m, chunker.simToWorld(p_edge.add(n_out.mul(0.12)), avg_floor), simDirToWorld(n_out).norm(), tang, 0.14, 2, false, c_seed * 7.1);
    }
}

fn addBreachRebarAndCables(
    m: *CadMesh,
    breaches: []const BreachSpan,
    shears: []const ShearFace,
    avg_floor: f32,
    y_deck: f32,
    anchor_opt: ?Vec2,
    cable_count: usize,
    seed: f32,
    mount_opt: ?AeroMount,
    cfg: params.MapArch,
) !void {
    _ = avg_floor;

    var cages_emitted: usize = 0;
    const max_cages: usize = if (cable_count >= 5) 4 else 3;
    for (shears, 0..) |sf, idx| {
        const face_h = sf.y_hi - sf.y_lo;
        if (face_h < 0.55) continue;
        const sf_seed = seed + @as(f32, @floatFromInt(idx)) * 2.9;

        if (idx < 4 and face_h >= 0.72) {
            try addBreachFractureCheek(m, sf, sf_seed);
        }

        if (cfg.ruin_rebar_density > 0.10 and cages_emitted < max_cages) {
            const hr = hash1(@as(f32, @floatFromInt(idx)) * 3.7, seed * 11.3, cfg.seed +% 251);
            if (idx > 1 and hr > cfg.ruin_rebar_density) continue;
            try addRebarCage(
                m,
                chunker.simToWorld(sf.sim_mid, sf.y_lo),
                sf.out_dir,
                sf.side_dir,
                sf.width,
                face_h,
                sf_seed,
            );
            cages_emitted += 1;
        }
    }

    if (cfg.ruin_cable_density > 0.10) {
        var bundles_emitted: usize = 0;
        const max_bundles: usize = if (cable_count >= 5) 3 else 2;
        for (breaches, 0..) |br, bi| {
            if (bundles_emitted >= max_bundles) break;
            const hr = hash1(@as(f32, @floatFromInt(bi)) * 5.3, seed * 7.1, cfg.seed +% 283);
            if (bi > 0 and hr > cfg.ruin_cable_density) continue;

            if (br.face_a != null and br.face_b != null) {
                const fa = br.face_a.?;
                const fb = br.face_b.?;
                const pa = chunker.simToWorld(fa.sim_mid, fa.y_hi - 0.36).add(fa.out_dir.mul(0.22));
                const pb = chunker.simToWorld(fb.sim_mid, fb.y_hi - 0.36).add(fb.out_dir.mul(0.22));
                const span = pa.dist(pb);
                if (span > 0.95 and span < 11.8 and !blocksMountSeg(mount_opt, fa.sim_mid, fb.sim_mid, -0.45)) {
                    const sag = std.math.clamp(span * (0.16 + 0.08 * hr), 0.34, 1.25);
                    try addCableBundle(m, pa, pb, cable_count, sag, 0.30, seed + @as(f32, @floatFromInt(bi)) * 4.1);
                    bundles_emitted += 1;
                } else if (anchor_opt != null) {
                    const p_drop_sim = fa.sim_mid.lerp(anchor_opt.?, 0.45);
                    if (!blocksMountSeg(mount_opt, fa.sim_mid, p_drop_sim, 0.0)) {
                        const p_drop = chunker.simToWorld(p_drop_sim, y_deck + 0.10);
                        if (pa.dist(p_drop) > 1.0 and pa.dist(p_drop) < 7.2) {
                            try addCableBundle(m, pa, p_drop, @max(@as(usize, 4), cable_count - 1), 0.48, 0.26, seed + 3.1);
                            bundles_emitted += 1;
                        }
                    }
                }
            } else if (br.face_a != null and anchor_opt != null) {
                const fa = br.face_a.?;
                const p_drop_sim = fa.sim_mid.lerp(anchor_opt.?, 0.55);
                if (!blocksMountSeg(mount_opt, fa.sim_mid, p_drop_sim, 0.0)) {
                    const pa = chunker.simToWorld(fa.sim_mid, fa.y_hi - 0.36).add(fa.out_dir.mul(0.22));
                    const pb = chunker.simToWorld(p_drop_sim, y_deck + 0.12);
                    if (pa.dist(pb) > 1.0 and pa.dist(pb) < 6.8) {
                        try addCableBundle(m, pa, pb, @max(@as(usize, 4), cable_count - 1), 0.46, 0.24, seed + 2.3);
                        bundles_emitted += 1;
                    }
                }
            }
        }
    }
}

fn addBreachFractureCheek(m: *CadMesh, sf: ShearFace, seed: f32) !void {
    const face_h = sf.y_hi - sf.y_lo;
    if (face_h < 0.72 or sf.width < 0.28) return;

    const h0 = hash1(sf.sim_mid.x * 1.9 + seed * 7.3, sf.sim_mid.y * 2.3, 641);
    const h1 = hash1(sf.sim_mid.y * 3.1 + seed * 5.1, sf.sim_mid.x * 1.7, 757);

    const ax_x = sf.out_dir;
    const ax_y = Vec3.init(0, 1, 0);
    const ax_z = ax_x.cross(ax_y).norm();

    const step1_out = 0.26 + 0.18 * h0;
    const step1_h = face_h * (0.30 + 0.12 * h1);
    const step1_w = sf.width * (0.74 + 0.10 * h0);
    const step1_c = chunker.simToWorld(sf.sim_mid, sf.y_lo + step1_h * 0.5 - 0.02).add(ax_x.mul(step1_out * 0.45));
    try addGroundedBlock(m, step1_c, ax_x, ax_y, ax_z, Vec3.init(step1_out * 0.55, step1_h * 0.5, step1_w * 0.5), s_slab_edge, s_rubble);

    const step2_out = 0.14 + 0.14 * h1;
    const step2_h = face_h * (0.32 + 0.10 * h0);
    const step2_w = sf.width * 0.52;
    const lat_sign: f32 = if (h0 > 0.5) 1.0 else -1.0;
    const step2_c = chunker.simToWorld(sf.sim_mid, sf.y_lo + step1_h * 0.85 + step2_h * 0.5)
        .add(ax_x.mul(step2_out * 0.45))
        .add(sf.side_dir.mul(lat_sign * sf.width * 0.14));
    try addGroundedBlock(m, step2_c, ax_x, ax_y, ax_z, Vec3.init(step2_out * 0.55, step2_h * 0.5, step2_w * 0.5), s_wall_dark, s_slab_edge);

    const n_sleeves: usize = if (sf.width >= 0.56) 3 else 2;
    const y_conduit = sf.y_hi - 0.36;
    for (0..n_sleeves) |si| {
        const hs = hash1(@as(f32, @floatFromInt(si)) * 4.3 + seed * 9.1, sf.width, 863);
        const tf = if (n_sleeves == 1) 0.0 else (@as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(n_sleeves - 1)) - 0.5);
        const p_in = chunker.simToWorld(sf.sim_mid, y_conduit + (hs - 0.5) * 0.14)
            .add(sf.side_dir.mul(tf * sf.width * 0.44))
            .sub(ax_x.mul(0.08));
        const p_out = p_in.add(ax_x.mul(0.28 + 0.14 * hs));
        try addTriRod(m, p_in, p_out, 0.068 + 0.022 * hs, if ((si & 1) == 0) s_steel_dk else s_pipe_dk);
    }
}

fn addInteriorMicroProps(
    m: *CadMesh,
    anc: Vec2,
    y_deck: f32,
    arch_id: u8,
    c_seed: f32,
    c_seed2: f32,
    mount_opt: ?AeroMount,
    cfg: params.MapArch,
) !void {
    var spots: [2]Vec2 = undefined;
    var n_spots: usize = 0;
    const base_ang = c_seed * std.math.tau + 0.45;
    for (0..6) |ki| {
        if (n_spots >= 2) break;
        const ang = base_ang + @as(f32, @floatFromInt(ki)) * (std.math.tau / 6.0);
        const rad: f32 = if (ki % 2 == 0) 2.05 else 1.55;
        const cand = anc.add(Vec2.fromAngle(ang).mul(rad));
        if (T.wall(cand) > -0.52) continue;
        if (blocksMountPt(mount_opt, cand, 0.0)) continue;
        if (n_spots == 1 and cand.dist(spots[0]) < 1.85) continue;
        spots[n_spots] = cand;
        n_spots += 1;
    }

    if (n_spots == 0) return;

    switch (arch_id) {
        0 => {
            try addCorrugatedCeilingFrag(m, chunker.simToWorld(spots[0], y_deck), c_seed * std.math.tau, c_seed2);
            if (n_spots >= 2) {
                try addBustedTransformer(m, chunker.simToWorld(spots[1], y_deck), c_seed2 * std.math.tau, c_seed + 1.3);
            }
        },
        1 => {
            try addVentFanShroud(m, chunker.simToWorld(spots[0], y_deck), c_seed2 * std.math.tau, c_seed);
            if (n_spots >= 2 and cfg.ruin_rubble_density > 0.25) {
                try addSculpturalRubble(m, chunker.simToWorld(spots[1], y_deck), Vec3.init(1, 0, 0), Vec3.init(0, 0, 1), 0.70, 2, true, c_seed * 6.7);
            }
        },
        else => {
            try addBustedTransformer(m, chunker.simToWorld(spots[0], y_deck), c_seed * std.math.tau, c_seed2 + 2.7);
            if (n_spots >= 2) {
                try addCorrugatedCeilingFrag(m, chunker.simToWorld(spots[1], y_deck), c_seed2 * std.math.tau, c_seed + 4.1);
            }
        },
    }

    if (cfg.ruin_rubble_density > 0.20) {
        try addSculpturalRubble(m, chunker.simToWorld(spots[0], y_deck), Vec3.init(1, 0, 0), Vec3.init(0, 0, 1), 0.85, 2, false, c_seed2 * 11.3);
    }
}

fn addVentFanShroud(m: *CadMesh, pos: Vec3, yaw: f32, seed: f32) !void {
    const v0 = m.verts.items.len;
    const h0 = hash1(seed * 7.1, pos.x, 911);
    try m.addBox(Vec3.init(0, 0.08, 0), Vec3.init(0.54, 0.08, 0.44), s_steel_dk, s_steel);
    try ops.addPipe(m, &.{
        Vec3.init(-0.34, 0.48, 0),
        Vec3.init(0.34, 0.48, 0),
    }, 0.44 + 0.06 * h0, 7, 1, s_flute);
    try m.addBox(Vec3.init(0, 0.48, 0), Vec3.init(0.28, 0.14, 0.14), s_tech, s_steel_dk);
    for (0..3) |vi| {
        const ang = @as(f32, @floatFromInt(vi)) * (std.math.tau / 3.0) + h0 * 1.4;
        const p_rim = Vec3.init(0.24, 0.48 + @sin(ang) * 0.38, @cos(ang) * 0.38);
        try addTriRod(m, Vec3.init(0.24, 0.48, 0), p_rim, 0.026, s_steel);
    }
    m.transformRange(v0, pos, yaw);
    m.applyGroundAO(v0, pos.y, 0.28, 0.72);
}

fn addBustedTransformer(m: *CadMesh, pos: Vec3, yaw: f32, seed: f32) !void {
    const v0 = m.verts.items.len;
    const h0 = hash1(seed * 9.3, pos.z, 947);
    try m.addBox(Vec3.init(0, 0.08, 0), Vec3.init(0.56, 0.08, 0.46), s_wall_dark, s_wall_cap);
    try m.addBox(Vec3.init(0, 0.46, 0), Vec3.init(0.42, 0.32, 0.32), s_tech, s_steel_dk);
    try m.addBox(Vec3.init(0, 0.46, 0.36), Vec3.init(0.34, 0.24, 0.06), s_flute, s_steel);
    try m.addBox(Vec3.init(0, 0.46, -0.36), Vec3.init(0.34, 0.24, 0.06), s_flute, s_steel);
    for (0..3) |ii| {
        const xf = (@as(f32, @floatFromInt(ii)) - 1.0) * 0.24;
        const bent = (ii == 2);
        const p_b = Vec3.init(xf, 0.76, 0);
        const p_t = if (bent)
            Vec3.init(xf + 0.14, 1.04, 0.12 * (h0 - 0.5))
        else
            Vec3.init(xf, 1.08 + 0.06 * @as(f32, @floatFromInt(ii & 1)), 0);
        try addTriRod(m, p_b, p_t, 0.042, s_wall_cap);
        const p_ring = lerp3(p_b, p_t, 0.52);
        try addTriRod(m, p_ring.sub(Vec3.init(0, 0.03, 0)), p_ring.add(Vec3.init(0, 0.03, 0)), 0.066, s_steel_dk);
    }
    try addTriRod(m, Vec3.init(0.36, 0.56, 0.12), Vec3.init(0.68, 0.08, 0.28), 0.032, s_cable);
    m.transformRange(v0, pos, yaw);
    m.applyGroundAO(v0, pos.y, 0.28, 0.72);
}

fn addCorrugatedCeilingFrag(m: *CadMesh, pos: Vec3, yaw: f32, seed: f32) !void {
    const v0 = m.verts.items.len;
    const h0 = hash1(seed * 5.9, pos.x, 977);
    const pitch: f32 = 0.30 + 0.16 * h0;
    const cp = @cos(pitch);
    const sp = @sin(pitch);
    const ax_x = Vec3.init(cp, sp, 0).norm();
    const ax_z = Vec3.init(0, 0, 1);
    const ax_y = ax_z.cross(ax_x).norm();

    const len: f32 = 1.38 + 0.32 * h0;
    const wid: f32 = 0.96 + 0.28 * h0;
    const center = Vec3.init(0, 0.22 + 0.14 * h0, 0);
    try addOrientedBox(m, center, ax_x, ax_y, ax_z, Vec3.init(len * 0.5, 0.07, wid * 0.5), s_slab_edge, s_slab_top);
    for ([_]f32{ -0.32, 0.0, 0.32 }) |zf| {
        const r_c = center.sub(ax_y.mul(0.095)).add(ax_z.mul(wid * zf));
        try addTriRod(m, r_c.sub(ax_x.mul(len * 0.46)), r_c.add(ax_x.mul(len * 0.46)), 0.052, s_flute);
    }
    const edge_hi = center.add(ax_x.mul(len * 0.48));
    try addTriRod(m, edge_hi.add(ax_z.mul(-0.24)), edge_hi.add(ax_z.mul(-0.24)).add(ax_x.mul(0.36)).add(Vec3.init(0, -0.06, 0)), 0.017, s_rebar);
    try addTriRod(m, edge_hi.add(ax_z.mul(0.22)), edge_hi.add(ax_z.mul(0.26)).add(ax_x.mul(0.42)).add(Vec3.init(0, 0.04, 0)), 0.017, s_rebar_lt);
    m.transformRange(v0, pos, yaw);
    m.applyGroundAO(v0, pos.y, 0.24, 0.74);
}

fn addBreachAndShoulderRubble(
    m: *CadMesh,
    in1: []const Vec2,
    in_shell: []const Vec2,
    is_breach: []const bool,
    breaches: []const BreachSpan,
    avg_floor: f32,
    y_plinth: f32,
    y_deck: f32,
    c_seed: f32,
    cfg: params.MapArch,
) !void {
    const n1 = in1.len;

    for (breaches, 0..) |br, bi| {
        const mid_seg = (br.start_seg + br.len_segs / 2) % n1;
        const nxt = (mid_seg + 1) % n1;
        const mid_o = in1[mid_seg].lerp(in1[nxt], 0.5);
        const mid_i = in_shell[mid_seg].lerp(in_shell[nxt], 0.5);
        const n_out = contour.leftNormal(in1[mid_seg], in1[nxt]).mul(-1.0);
        const tang = simDirToWorld(in1[nxt].sub(in1[mid_seg])).norm();
        const out_w = simDirToWorld(n_out).norm();

        const sill_pos = chunker.simToWorld(mid_o.lerp(mid_i, 0.72), @min(y_deck, y_plinth + 0.06));
        try addSculpturalRubble(m, sill_pos, out_w.mul(-1.0), tang, 0.55, 3, true, c_seed + @as(f32, @floatFromInt(bi)) * 4.7);
    }

    var shoulders: usize = 0;
    for (0..n1) |idx| {
        if (shoulders >= 4) break;
        const nxt = (idx + 1) % n1;
        const prev = (idx + n1 - 1) % n1;
        const is_shoulder = (!is_breach[idx] and (is_breach[nxt] or is_breach[prev])) or is_breach[idx];
        if (!is_shoulder) continue;
        const hr = hash1(@as(f32, @floatFromInt(idx)) * 2.9, c_seed * 17.3, cfg.seed +% 313);
        if (hr > cfg.ruin_rubble_density) continue;

        const mid_sim = in1[idx].lerp(in1[nxt], 0.5);
        const n_out = contour.leftNormal(in1[idx], in1[nxt]).mul(-1.0);
        const tang = simDirToWorld(in1[nxt].sub(in1[idx])).norm();

        const r_pos = chunker.simToWorld(mid_sim.add(n_out.mul(0.40)), avg_floor);
        try addSculpturalRubble(m, r_pos, simDirToWorld(n_out).norm(), tang, 0.15, 2, false, hr + c_seed);
        shoulders += 1;
    }
}

fn addPrecastRoofSlab(
    m: *CadMesh,
    p_hi: Vec3,
    p_lo: Vec3,
    width: f32,
    thick: f32,
    with_rebar: bool,
    seed: f32,
) !void {
    const d = p_lo.sub(p_hi);
    const len = d.len();
    if (len < 0.65) return;

    const ax_x = d.mul(1.0 / len);
    var az_raw = ax_x.cross(Vec3.init(0, 1, 0));
    if (az_raw.dot(az_raw) < 1e-6) az_raw = Vec3.init(0, 0, 1);
    const ax_z = az_raw.norm();
    const ax_y = ax_z.cross(ax_x).norm();

    const center = lerp3(p_hi, p_lo, 0.5);
    try addOrientedBox(m, center, ax_x, ax_y, ax_z, Vec3.init(len * 0.5, thick * 0.5, width * 0.5), s_slab_edge, s_slab_top);

    for ([_]f32{ -0.30, 0.30 }) |zf| {
        const rib_c = center.sub(ax_y.mul(thick * 0.5 + 0.065)).add(ax_z.mul(width * zf));
        try addOrientedBox(m, rib_c, ax_x, ax_y, ax_z, Vec3.init(len * 0.45, 0.075, 0.095), s_wall_dark, s_wall_dark);
    }

    if (with_rebar) {
        const n_bars: usize = 4;
        var min_reach: f32 = 9.0;
        for (0..n_bars) |ri| {
            const hr = hash1(@as(f32, @floatFromInt(ri)) * 4.3, seed * 9.7, 401);
            const zf = (@as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(n_bars - 1)) - 0.5) * (width * 0.78);
            const reach = 0.34 + 0.36 * hr;
            min_reach = @min(min_reach, reach);
            const r_in = p_hi.add(ax_z.mul(zf)).add(ax_x.mul(0.08));
            const r_out = p_hi.add(ax_z.mul(zf + (hr - 0.5) * 0.08)).sub(ax_x.mul(reach)).add(ax_y.mul((hr - 0.42) * 0.14));
            try addTriRod(m, r_in, r_out, 0.018, if ((ri & 1) == 1) s_rebar_lt else s_rebar);
        }
        const z_edge = width * 0.41;
        for ([_]f32{ 0.16, @min(0.36, min_reach * 0.88) }) |dist_out| {
            const t_l = p_hi.sub(ax_x.mul(dist_out)).sub(ax_z.mul(z_edge));
            const t_r = p_hi.sub(ax_x.mul(dist_out)).add(ax_z.mul(z_edge));
            try addTriRod(m, t_l, t_r, 0.014, s_rebar);
        }
    }
}

fn addSculpturalRubble(m: *CadMesh, base_pos: Vec3, out_n: Vec3, tang: Vec3, max_out: f32, count: usize, chunky: bool, seed: f32) !void {
    const up = Vec3.init(0, 1, 0);
    for (0..count) |ci| {
        const h_a = hash1(@as(f32, @floatFromInt(ci)) * 3.1 + seed * 7.3, seed, 521);
        const h_b = hash1(@as(f32, @floatFromInt(ci)) * 5.7 + seed * 11.9, seed * 2.1, 617);
        const h_c = hash1(@as(f32, @floatFromInt(ci)) * 8.3 + seed * 3.7, h_a, 733);

        const hx: f32 = if (chunky) 0.28 + 0.30 * h_a else 0.18 + 0.22 * h_a;
        const hy: f32 = if (chunky) 0.14 + 0.18 * h_b else 0.10 + 0.14 * h_b;
        const hz: f32 = if (chunky)
            std.math.clamp(0.20 + 0.22 * h_c, 0.18, @max(max_out * 0.90, 0.22))
        else
            std.math.clamp(0.09 + 0.08 * h_c, 0.08, @max(max_out * 0.85, 0.09));

        const off_t = (h_a - 0.5) * (if (chunky) @as(f32, 1.45) else @as(f32, 1.05));
        const off_o = (h_b - 0.5) * @max(max_out - hz, 0.02);
        const pos = base_pos.add(tang.mul(off_t)).add(out_n.mul(off_o)).add(up.mul(hy * 0.62));

        const pitch = (h_c - 0.5) * 0.62;
        const cp = @cos(pitch);
        const sp = @sin(pitch);
        const ax_x = tang.mul(cp).add(up.mul(sp)).norm();
        const ax_z = ax_x.cross(up).norm();
        const ax_y = ax_z.cross(ax_x).norm();

        const surf = if ((ci & 1) == 0) s_rubble else s_rubble_lt;
        try addGroundedBlock(m, pos, ax_x, ax_y, ax_z, Vec3.init(hx, hy, hz), surf, surf);
    }
}

fn addPolyCapTop(gpa: std.mem.Allocator, m: *CadMesh, pts: []const Vec2, y: f32, top: Surf) !void {
    if (pts.len < 3) return;
    var area2: f32 = 0;
    for (0..pts.len) |idx| {
        const a = pts[idx];
        const b = pts[(idx + 1) % pts.len];
        area2 += a.x * b.y - b.x * a.y;
    }
    const rev = area2 > 0;
    var ring: std.ArrayList(usize) = .empty;
    defer ring.deinit(gpa);
    try ring.ensureTotalCapacity(gpa, pts.len);

    var min_z: f32 = 1e9;
    var max_z: f32 = -1e9;
    for (pts) |p| {
        min_z = @min(min_z, p.y);
        max_z = @max(max_z, p.y);
    }
    const span_z = @max(max_z - min_z, 0.25);
    for (0..pts.len) |idx| ring.appendAssumeCapacity(if (rev) pts.len - 1 - idx else idx);

    const vb = top.vBounds();
    const v_pad = (vb[1] - vb[0]) * 0.14;
    const v_lo = vb[0] + v_pad;
    const v_hi = vb[1] - v_pad;
    const v_span = v_hi - v_lo;
    const us = 1.0 / @max(top.u_scale, 0.05);

    var guard: usize = pts.len * pts.len;
    while (ring.items.len > 2 and guard > 0) : (guard -= 1) {
        var clipped = false;
        const rn = ring.items.len;
        for (0..rn) |idx| {
            const ia = ring.items[(idx + rn - 1) % rn];
            const ib = ring.items[idx];
            const ic = ring.items[(idx + 1) % rn];
            const a = pts[ia];
            const b = pts[ib];
            const c = pts[ic];
            if (cross2(a, b, c) >= -1e-6) continue;
            var inside = false;
            for (ring.items) |k| {
                if (k == ia or k == ib or k == ic) continue;
                if (ptInTri2(pts[k], a, b, c)) {
                    inside = true;
                    break;
                }
            }
            if (inside) continue;
            const va = v_lo + v_span * std.math.clamp((a.y - min_z) / span_z, 0.0, 1.0);
            const vb_ = v_lo + v_span * std.math.clamp((b.y - min_z) / span_z, 0.0, 1.0);
            const vc = v_lo + v_span * std.math.clamp((c.y - min_z) / span_z, 0.0, 1.0);
            try m.addTri(
                Vec3.init(a.x, y, a.y),
                Vec3.init(b.x, y, b.y),
                Vec3.init(c.x, y, c.y),
                .{ a.x * us, va },
                .{ b.x * us, vb_ },
                .{ c.x * us, vc },
                top,
            );
            _ = ring.orderedRemove(idx);
            clipped = true;
            break;
        }
        if (!clipped) break;
    }
}

fn addGroundedBlock(m: *CadMesh, center: Vec3, ax_x: Vec3, ax_y: Vec3, ax_z: Vec3, half: Vec3, side: Surf, top: Surf) !void {
    const dx = ax_x.mul(half.x);
    const dy = ax_y.mul(half.y);
    const dz = ax_z.mul(half.z);

    const p000 = center.sub(dx).sub(dy).sub(dz);
    const p100 = center.add(dx).sub(dy).sub(dz);
    const p110 = center.add(dx).add(dy).sub(dz);
    const p010 = center.sub(dx).add(dy).sub(dz);
    const p001 = center.sub(dx).sub(dy).add(dz);
    const p101 = center.add(dx).sub(dy).add(dz);
    const p111 = center.add(dx).add(dy).add(dz);
    const p011 = center.sub(dx).add(dy).add(dz);

    try m.addQuad(p001, p101, p111, p011, side);
    try m.addQuad(p100, p000, p010, p110, side);
    try m.addQuad(p101, p100, p110, p111, side);
    try m.addQuad(p000, p001, p011, p010, side);
    try m.addQuad(p011, p111, p110, p010, top);
}

fn addOrientedBox(m: *CadMesh, center: Vec3, ax_x: Vec3, ax_y: Vec3, ax_z: Vec3, half: Vec3, side: Surf, top: Surf) !void {
    const dx = ax_x.mul(half.x);
    const dy = ax_y.mul(half.y);
    const dz = ax_z.mul(half.z);

    const p000 = center.sub(dx).sub(dy).sub(dz);
    const p100 = center.add(dx).sub(dy).sub(dz);
    const p110 = center.add(dx).add(dy).sub(dz);
    const p010 = center.sub(dx).add(dy).sub(dz);
    const p001 = center.sub(dx).sub(dy).add(dz);
    const p101 = center.add(dx).sub(dy).add(dz);
    const p111 = center.add(dx).add(dy).add(dz);
    const p011 = center.sub(dx).add(dy).add(dz);

    try m.addQuad(p001, p101, p111, p011, side);
    try m.addQuad(p100, p000, p010, p110, side);
    try m.addQuad(p101, p100, p110, p111, side);
    try m.addQuad(p000, p001, p011, p010, side);
    try m.addQuad(p011, p111, p110, p010, top);
    try m.addQuad(p000, p100, p101, p001, side);
}

fn addTriRod(m: *CadMesh, p0: Vec3, p1: Vec3, radius: f32, s: Surf) !void {
    const d = p1.sub(p0);
    const len = d.len();
    if (len < 1e-4) return;
    const fwd = d.mul(1.0 / len);
    var u_ax = fwd.cross(Vec3.init(0, 1, 0));
    if (u_ax.dot(u_ax) < 1e-6) u_ax = fwd.cross(Vec3.init(1, 0, 0));
    u_ax = u_ax.norm();
    const v_ax = u_ax.cross(fwd).norm();

    const r = radius * 1.12;
    const corners = [3]Vec3{
        u_ax.mul(r),
        u_ax.mul(-0.5 * r).add(v_ax.mul(0.8660254 * r)),
        u_ax.mul(-0.5 * r).sub(v_ax.mul(0.8660254 * r)),
    };
    const ub = len / @max(s.u_scale, 0.05);
    for (0..3) |k| {
        const c0 = corners[k];
        const c1 = corners[(k + 1) % 3];
        try m.addQuadUV(p0.add(c1), p0.add(c0), p1.add(c0), p1.add(c1), 0.0, ub, s);
    }
}

fn addCableStrand(
    m: *CadMesh,
    p0: Vec3,
    p1: Vec3,
    right: Vec3,
    sag: f32,
    sway: f32,
    radius: f32,
    steps: usize,
    s: Surf,
) !void {
    var pts: [9]Vec3 = undefined;
    const n_pts = std.math.clamp(steps + 1, 3, pts.len);
    for (0..n_pts) |idx| {
        const t = @as(f32, @floatFromInt(idx)) / @as(f32, @floatFromInt(n_pts - 1));
        const arch = 4.0 * t * (1.0 - t);
        var pt = lerp3(p0, p1, t);
        pt.y -= sag * arch;
        pt = pt.add(right.mul(sway * arch));
        pts[idx] = pt;
    }

    var u_acc: f32 = 0;
    for (0..n_pts - 1) |si| {
        const a = pts[si];
        const b = pts[si + 1];
        const d = b.sub(a);
        const len = d.len();
        if (len < 1e-4) continue;
        const fwd = d.mul(1.0 / len);
        var u_ax = fwd.cross(Vec3.init(0, 1, 0));
        if (u_ax.dot(u_ax) < 1e-6) u_ax = fwd.cross(Vec3.init(1, 0, 0));
        u_ax = u_ax.norm();
        const v_ax = u_ax.cross(fwd).norm();
        const dirs = [3]Vec3{
            u_ax,
            u_ax.mul(-0.5).add(v_ax.mul(0.8660254)),
            u_ax.mul(-0.5).sub(v_ax.mul(0.8660254)),
        };
        const r = radius * 1.08;
        const du = len / @max(s.u_scale, 0.05);
        for (0..3) |k| {
            const n0 = dirs[k];
            const n1 = dirs[(k + 1) % 3];
            try m.addSmoothQuad(
                a.add(n1.mul(r)),
                a.add(n0.mul(r)),
                b.add(n0.mul(r)),
                b.add(n1.mul(r)),
                n1,
                n0,
                u_acc,
                u_acc + du,
                s,
            );
        }
        u_acc += du;
    }
}

fn hash1(x: f32, y: f32, seed: u32) f32 {
    const s = @sin(x * 127.1 + y * 311.7 + @as(f32, @floatFromInt(seed)) * 17.3) * 43758.547;
    return std.math.clamp(s - @floor(s), 0.0, 0.999999);
}

fn hashU32(p: Vec2, seed: u32) u32 {
    const ix: i32 = @intFromFloat(@round(p.x * 4.0));
    const iy: i32 = @intFromFloat(@round(p.y * 4.0));
    var h: u32 = @bitCast(ix *% 374761393 +% iy *% 668265263);
    h ^= seed *% 2246822519;
    h = (h ^ (h >> 13)) *% 1274126177;
    return h ^ (h >> 16);
}

fn lerp3(a: Vec3, b: Vec3, t: f32) Vec3 {
    return Vec3.init(
        a.x + (b.x - a.x) * t,
        a.y + (b.y - a.y) * t,
        a.z + (b.z - a.z) * t,
    );
}

fn simDirToWorld(d: Vec2) Vec3 {
    return Vec3.init(d.x, 0.0, -d.y);
}

fn anyPerp(n: Vec3) Vec3 {
    const ref = if (@abs(n.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(1, 0, 0);
    return ref.cross(n).norm();
}

fn cross2(a: Vec2, b: Vec2, c: Vec2) f32 {
    return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
}

fn ptInTri2(p: Vec2, a: Vec2, b: Vec2, c: Vec2) bool {
    const c1 = cross2(a, b, p);
    const c2 = cross2(b, c, p);
    const c3 = cross2(c, a, p);
    return (c1 <= 0 and c2 <= 0 and c3 <= 0) or (c1 >= 0 and c2 >= 0 and c3 >= 0);
}

fn allDeepInside(pts: []const Vec2, max_w: f32) bool {
    for (pts) |p| if (T.wall(p) > max_w) return false;
    return true;
}

fn isSpanInside(a: Vec2, b: Vec2, max_w: f32) bool {
    if (T.wall(a.lerp(b, 0.25)) > max_w) return false;
    if (T.wall(a.lerp(b, 0.50)) > max_w) return false;
    if (T.wall(a.lerp(b, 0.75)) > max_w) return false;
    return true;
}

fn pointInPoly(p: Vec2, pts: []const Vec2) bool {
    var inside = false;
    const n = pts.len;
    var prev = n - 1;
    for (0..n) |idx| {
        const a = pts[idx];
        const b = pts[prev];
        if ((a.y > p.y) != (b.y > p.y)) {
            const x_int = a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y);
            if (p.x < x_int) inside = !inside;
        }
        prev = idx;
    }
    return inside;
}

fn findInteriorAnchor(in_pts: []const Vec2, centroid: Vec2) ?Vec2 {
    if (in_pts.len < 3) return null;
    if (T.wall(centroid) < -0.95 and pointInPoly(centroid, in_pts)) return centroid;

    var best_p: ?Vec2 = null;
    var best_w: f32 = -0.55;
    const n = in_pts.len;
    const stride: usize = @max(@as(usize, 1), n / 12);

    var idx: usize = 0;
    while (idx < n) : (idx += stride) {
        const p = in_pts[idx];
        const cands = [3]Vec2{
            p.lerp(centroid, 0.35),
            p.lerp(in_pts[(idx + n / 2) % n], 0.50),
            p.lerp(in_pts[(idx + n / 3) % n], 0.50),
        };
        for (cands) |cand| {
            const w = T.wall(cand);
            if (w < best_w and pointInPoly(cand, in_pts)) {
                best_w = w;
                best_p = cand;
            }
        }
    }
    return best_p;
}

fn findThickestInterior(loop: contour.Loop) ?struct { pos: Vec2, r_thick: f32 } {
    if (loop.area < 52.0 or loop.pts.len < 3) return null;
    const x_min = loop.min_p.x + 2.0;
    const x_max = loop.max_p.x - 2.0;
    const y_min = loop.min_p.y + 2.0;
    const y_max = loop.max_p.y - 2.0;
    if (x_max < x_min or y_max < y_min) return null;

    var best_p: ?Vec2 = null;
    var best_r: f32 = 2.90;

    var py = y_min;
    while (py <= y_max) : (py += 1.0) {
        var px = x_min;
        while (px <= x_max) : (px += 1.0) {
            const p = Vec2.init(px, py);
            if (!pointInPoly(p, loop.pts)) continue;
            const w = T.wall(p);
            const r_thick = -w;
            if (r_thick < best_r) continue;
            if (p.dist(dragon_pit) <= 13.5 or p.dist(baron_pit) <= 13.5) continue;
            if (T.wall(p.add(.{ .x = 2.0, .y = 0.0 })) >= -0.5) continue;
            if (T.wall(p.add(.{ .x = -2.0, .y = 0.0 })) >= -0.5) continue;
            if (T.wall(p.add(.{ .x = 0.0, .y = 2.0 })) >= -0.5) continue;
            if (T.wall(p.add(.{ .x = 0.0, .y = -2.0 })) >= -0.5) continue;
            best_r = r_thick;
            best_p = p;
        }
    }
    if (best_p) |bp| return .{ .pos = bp, .r_thick = best_r };
    return null;
}

fn classifyAeroMount(loop: contour.Loop, is_pit: bool, cfg: params.MapArch) ?AeroMount {
    if (is_pit or loop.area < 52.0) return null;
    const thick = findThickestInterior(loop) orelse return null;
    const p_deep = thick.pos;
    const r_thick = thick.r_thick;
    const is_red = (p_deep.x + p_deep.y) > T.size;
    const sym = if (is_red) Vec2.init(T.size - p_deep.x, T.size - p_deep.y) else p_deep;

    if (r_thick >= 3.68 and loop.area >= 76.0) {
        const hx: u32 = @intFromFloat(@max(0.0, @floor(sym.x * 0.13 + sym.y * 0.19)));
        const hy: u32 = @intFromFloat(@max(0.0, @floor(sym.x * 0.09)));
        const bucket = (hx +% hy +% cfg.seed) % 4;
        const kind: AeroMountKind = switch (bucket) {
            0 => .lander_rocket,
            1 => .satellite,
            2 => .launch_rocket,
            else => .satellite,
        };
        return .{
            .pos = p_deep,
            .sym = sym,
            .r_thick = r_thick,
            .clear_r = 4.2,
            .is_red = is_red,
            .kind = kind,
        };
    }

    if (r_thick >= 2.95 and r_thick < 3.68 and loop.area >= 56.0) {
        return .{
            .pos = p_deep,
            .sym = sym,
            .r_thick = r_thick,
            .clear_r = 3.4,
            .is_red = is_red,
            .kind = .rooftop_solar,
        };
    }

    return null;
}

fn addAeroMount(m: *CadMesh, mount: AeroMount, y_deck: f32, cfg: params.MapArch) !void {
    const fy = T.floor(mount.pos);
    const y_base_bot = @min(y_deck, fy) - 0.35;
    const xz = chunker.simToXZ(mount.pos);
    const v_ped = m.verts.items.len;

    switch (mount.kind) {
        .lander_rocket, .launch_rocket => {
            const y_mount = fy + std.math.clamp(cfg.ruin_wall_h_min * 0.92, 1.35, 1.85);
            const r_low = std.math.clamp(mount.r_thick - 0.55, 3.40, 3.85);
            try ops.addCylinder(m, xz, y_base_bot, y_mount - 0.32, r_low, r_low - 0.18, 8, 0.06, s_wall_dark, s_wall_cap);
            try ops.addCylinder(m, xz, y_mount - 0.42, y_mount + 0.04, 3.45, 3.38, 8, 0.05, s_wall_outer, s_deck_top);
            m.applyGroundAO(v_ped, y_deck, 0.45, 0.68);

            const aim_yaw: f32 = @as(f32, if (mount.is_red) std.math.pi else 0.0) +
                (hash1(mount.sym.x * 0.11, mount.sym.y * 0.17, cfg.seed) - 0.5) * 1.40;
            try aerospace.addLunarRocket(m, mount.pos, y_mount, aim_yaw, mount.kind == .lander_rocket, mount.is_red);
        },
        .satellite => {
            const y_mount = fy + std.math.clamp(cfg.ruin_wall_h_min * 0.92, 1.35, 1.85);
            const r_low = std.math.clamp(mount.r_thick - 0.62, 3.25, 3.72);
            try ops.addCylinder(m, xz, y_base_bot, y_mount - 0.32, r_low, r_low - 0.18, 8, 0.06, s_wall_dark, s_wall_cap);
            try ops.addCylinder(m, xz, y_mount - 0.42, y_mount + 0.04, 3.26, 3.18, 8, 0.05, s_wall_outer, s_deck_top);
            m.applyGroundAO(v_ped, y_deck, 0.45, 0.68);

            const dish_yaw: f32 = -2.35 + (hash1(mount.sym.x * 0.21, mount.sym.y * 0.13, cfg.seed) - 0.5) * 0.95;
            try aerospace.addDeepSpaceSatellite(m, mount.pos, y_mount, dish_yaw, mount.is_red);
        },
        .rooftop_solar => {
            const y_mount = fy + std.math.clamp(cfg.ruin_wall_h_min * 0.86, 1.25, 1.72);
            const r_ped = std.math.clamp(mount.r_thick * 0.88, 2.35, 3.35);
            try ops.addCylinder(m, xz, y_base_bot, y_mount + 0.04, r_ped, r_ped - 0.16, 8, 0.05, s_wall_outer, s_deck_top);
            m.applyGroundAO(v_ped, y_deck, 0.42, 0.70);

            try aerospace.addRooftopSolarArray(m, mount.pos, y_mount, mount.r_thick, mount.is_red, cfg.seed);
        },
    }
}

fn blocksMountPt(mount_opt: ?AeroMount, p: Vec2, pad_delta: f32) bool {
    const mount = mount_opt orelse return false;
    return p.dist(mount.pos) < (mount.clear_r + pad_delta);
}

fn blocksMountSeg(mount_opt: ?AeroMount, a: Vec2, b: Vec2, pad_delta: f32) bool {
    const mount = mount_opt orelse return false;
    return mount.pos.segDist(a, b) < (mount.clear_r + pad_delta);
}
