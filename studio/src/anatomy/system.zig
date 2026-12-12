const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const Vec3 = math.Vec3;
const Region = spec.Region;
const QuadMesh = qm.QuadMesh;

pub inline fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0.0, 1.0);
}
pub inline fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}
pub inline fn lerpV(a: Vec3, b: Vec3, t: f32) Vec3 {
    return a.mul(1.0 - t).add(b.mul(t));
}
pub inline fn vecLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}
pub inline fn safeNorm(v: Vec3, fallback: Vec3) Vec3 {
    const l2 = v.dot(v);
    return if (l2 > 1e-12) v.mul(1.0 / @sqrt(l2)) else fallback;
}
pub inline fn projectPerp(v: Vec3, axis: Vec3) Vec3 {
    return v.sub(axis.mul(v.dot(axis)));
}
pub inline fn vecMin(a: Vec3, b: Vec3) Vec3 {
    return Vec3.init(@min(a.x, b.x), @min(a.y, b.y), @min(a.z, b.z));
}
pub inline fn vecMax(a: Vec3, b: Vec3) Vec3 {
    return Vec3.init(@max(a.x, b.x), @max(a.y, b.y), @max(a.z, b.z));
}
pub inline fn aabbDist2(bmin: Vec3, bmax: Vec3, p: Vec3) f32 {
    const dx = @max(@max(bmin.x - p.x, 0.0), p.x - bmax.x);
    const dy = @max(@max(bmin.y - p.y, 0.0), p.y - bmax.y);
    const dz = @max(@max(bmin.z - p.z, 0.0), p.z - bmax.z);
    return dx * dx + dy * dy + dz * dz;
}
pub inline fn evalQuad(p0: Vec3, pmid: Vec3, p1: Vec3, t: f32) Vec3 {
    const om = 1.0 - t;
    return p0.mul(om * om).add(pmid.mul(2.0 * om * t)).add(p1.mul(t * t));
}
pub inline fn hermite(p0: f32, m0: f32, p1: f32, m1: f32, t: f32) f32 {
    const t2 = t * t;
    const t3 = t2 * t;
    return (2.0 * t3 - 3.0 * t2 + 1.0) * p0 + (t3 - 2.0 * t2 + t) * m0 + (-2.0 * t3 + 3.0 * t2) * p1 + (t3 - t2) * m1;
}

pub fn evalCatmullRom(pts: []const Vec3, u_in: f32) Vec3 {
    const n = pts.len;
    std.debug.assert(n >= 2);
    const u = clamp01(u_in);
    const scaled = u * @as(f32, @floatFromInt(n - 1));
    const idx1 = @min(@as(usize, @intFromFloat(@floor(scaled))), n - 2);
    const t = scaled - @as(f32, @floatFromInt(idx1));
    const p0 = pts[if (idx1 > 0) idx1 - 1 else 0];
    const p1 = pts[idx1];
    const p2 = pts[idx1 + 1];
    const p3 = pts[@min(idx1 + 2, n - 1)];
    const t2 = t * t;
    const t3 = t2 * t;
    return p1.mul(2.0).add(p2.sub(p0).mul(t)).add(p0.mul(2.0).sub(p1.mul(5.0)).add(p2.mul(4.0)).sub(p3).mul(t2)).add(p3.sub(p0).add(p1.mul(3.0)).sub(p2.mul(3.0)).mul(t3)).mul(0.5);
}

pub fn stepTubeAxis(tan: Vec3, hint_or_prev: Vec3, eps: f32) struct { u: Vec3, v: Vec3 } {
    var v_ax = projectPerp(hint_or_prev, tan);
    if (v_ax.dot(v_ax) < eps) {
        const alt = if (@abs(tan.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(1, 0, 0);
        v_ax = projectPerp(alt, tan);
    }
    v_ax = v_ax.norm();
    return .{ .u = v_ax.cross(tan).norm(), .v = v_ax };
}

pub const AnatLayer = enum(u8) { bone = 0, muscle = 1, fat = 2, vessel = 3 };
pub const LayerMask = packed struct { bone: bool = true, muscle: bool = true, fat: bool = true, vessel: bool = true };
pub const MAX_STATIONS: usize = 12;

pub const AnatStrand = struct {
    name: []const u8,
    layer: AnatLayer,
    n_pts: usize,
    pts: [MAX_STATIONS]Vec3,
    ru: [MAX_STATIONS]f32,
    rv: [MAX_STATIONS]f32,
    up_hint: Vec3 = Vec3.init(0, 0, 1),
    radial_segs: u8 = 8,
    tendon_start: f32 = 0.0,
    tendon_end: f32 = 1.0,
    skin_blend: f32 = 0.012,
    supports_skin: bool = true,
    visible: bool = true,
    part_mask: u16 = 0,
};

pub const SdfSeg = struct { a: Vec3, b: Vec3, u_ax: Vec3, v_ax: Vec3, ru_a: f32, ru_b: f32, rv_a: f32, rv_b: f32 };
pub const SdfStrand = struct { seg_start: u32, seg_count: u32, bmin: Vec3, bmax: Vec3, is_bone: bool, is_fascia: bool, is_fat_pad: bool = false, part_mask: u16 };

const N_BANDS: usize = 32;
const Y_MARGIN: f32 = 0.145;
const SMOOTH_K: f32 = 0.014;

inline fn bandIdx(y: f32, y_min: f32, y_inv: f32) usize {
    return @intFromFloat(std.math.clamp(@floor((y - y_min) * y_inv), 0, @as(f32, N_BANDS - 1)));
}

fn smoothLogSum(near_sd: []const f32, d_hard: f32, k: f32) f32 {
    const cutoff = k * 6.0;
    var sum_w: f32 = 0.0;
    for (near_sd) |sd| {
        const diff = sd - d_hard;
        if (diff < cutoff) {
            const u = diff / cutoff;
            sum_w += @exp(-diff / k) * (1.0 - u) * (1.0 - u);
        }
    }
    return d_hard - k * @log(@max(sum_w, 1.0));
}

pub const EvalRes = struct { d: f32, d_hard: f32, bone_prox: f32 };

pub const TissueGrid = struct {
    gpa: std.mem.Allocator,
    segs: std.ArrayList(SdfSeg) = .empty,
    strands: std.ArrayList(SdfStrand) = .empty,
    band_offsets: []u32,
    band_counts: []u32,
    band_items: []u32,
    y_min: f32,
    y_inv: f32,
    pub fn deinit(g: *TissueGrid) void {
        g.segs.deinit(g.gpa);
        g.strands.deinit(g.gpa);
        g.gpa.free(g.band_offsets);
        g.gpa.free(g.band_counts);
        g.gpa.free(g.band_items);
    }
    fn scanBand(g: *const TissueGrid, p: Vec3, part_mask: u16, skip_fat_pad: bool, env_k: ?f32) EvalRes {
        const ib = bandIdx(p.y, g.y_min, g.y_inv);
        const off = g.band_offsets[ib];
        const cnt = g.band_counts[ib];
        const items = if (cnt > 0) g.band_items[off .. off + cnt] else null;
        const n_all = if (items) |it| it.len else g.strands.items.len;
        var d_hard: f32 = 1e6;
        var d_hard_solid: f32 = 1e6;
        var bone_min: f32 = 1e6;
        var near_sd: [256]f32 = undefined;
        var near_n: usize = 0;
        for (0..n_all) |ii| {
            const sid = if (items) |it| it[ii] else @as(u32, @intCast(ii));
            const st = &g.strands.items[sid];
            if ((st.part_mask & part_mask) == 0 or (skip_fat_pad and st.is_fat_pad)) continue;
            if ((items != null or skip_fat_pad) and aabbDist2(st.bmin, st.bmax, p) > 0.125 * 0.125) continue;
            const sd = strandDist(g, st, p);
            if (sd < d_hard) d_hard = sd;
            if (!st.is_fascia and sd < d_hard_solid) d_hard_solid = sd;
            if (st.is_bone and sd < bone_min) bone_min = sd;
            if (items != null and near_n < near_sd.len) {
                near_sd[near_n] = sd;
                near_n += 1;
            }
        }
        if (env_k) |k_val| return .{ .d = if (d_hard > 1e5) d_hard else smoothLogSum(near_sd[0..near_n], d_hard, k_val), .d_hard = d_hard, .bone_prox = 0 };
        if (cnt == 0) return .{ .d = d_hard, .d_hard = d_hard_solid, .bone_prox = clamp01(1.0 - (bone_min - d_hard_solid) / 0.018) };
        const dh = if (d_hard_solid < 1e5) d_hard_solid else d_hard;
        return .{ .d = smoothLogSum(near_sd[0..near_n], d_hard, SMOOTH_K), .d_hard = dh, .bone_prox = clamp01(1.0 - (bone_min - dh) / 0.018) };
    }
    pub fn eval(g: *const TissueGrid, p: Vec3) EvalRes {
        return g.evalForParts(p, 0xFFFF);
    }
    pub fn evalForParts(g: *const TissueGrid, p: Vec3, part_mask: u16) EvalRes {
        return g.scanBand(p, part_mask, false, null);
    }
    pub fn evalEnvelope(g: *const TissueGrid, p: Vec3, part_mask: u16, k_in: f32) struct { d: f32, d_hard: f32 } {
        const r = g.scanBand(p, part_mask, true, std.math.clamp(k_in, 0.004, 0.016));
        return .{ .d = r.d, .d_hard = r.d_hard };
    }
    fn evalGrad(g: *const TissueGrid, p: Vec3, e: f32, hard: bool) Vec3 {
        const ax = [3]Vec3{ Vec3.init(e, 0, 0), Vec3.init(0, e, 0), Vec3.init(0, 0, e) };
        var d: [3]f32 = undefined;
        for (ax, 0..) |o, i| {
            const a = g.eval(p.add(o));
            const b = g.eval(p.sub(o));
            d[i] = if (hard) a.d_hard - b.d_hard else a.d - b.d;
        }
        return safeNorm(Vec3.init(d[0], d[1], d[2]), Vec3.init(0, 1, 0));
    }
    pub fn gradHard(g: *const TissueGrid, p: Vec3) Vec3 {
        return g.evalGrad(p, 0.0015, true);
    }
    pub fn grad(g: *const TissueGrid, p: Vec3) Vec3 {
        return g.evalGrad(p, 0.0020, false);
    }
};

inline fn strandDist(g: *const TissueGrid, st: *const SdfStrand, p: Vec3) f32 {
    var best: f32 = 1e6;
    for (g.segs.items[st.seg_start .. st.seg_start + st.seg_count]) |*s| best = @min(best, segDist(s, p));
    return best;
}

fn segDist(s: *const SdfSeg, p: Vec3) f32 {
    const ab = s.b.sub(s.a);
    const ab2 = ab.dot(ab);
    const t = if (ab2 > 1e-8) clamp01(p.sub(s.a).dot(ab) / ab2) else 0.0;
    const rel = p.sub(s.a.add(ab.mul(t)));
    const ru = @max(s.ru_a + (s.ru_b - s.ru_a) * t, 0.002);
    const rv = @max(s.rv_a + (s.rv_b - s.rv_a) * t, 0.002);
    const du = rel.dot(s.u_ax);
    const dv = rel.dot(s.v_ax);
    const tan_dir = if (ab2 > 1e-8) ab.mul(1.0 / @sqrt(ab2)) else Vec3.init(0, 1, 0);
    const dt = rel.dot(tan_dir);
    const r_avg = @min(ru, rv);
    const k0 = @sqrt((du / ru) * (du / ru) + (dv / rv) * (dv / rv) + (dt / r_avg) * (dt / r_avg));
    if (k0 < 1e-5) return -r_avg;
    const k1 = @sqrt((du / (ru * ru)) * (du / (ru * ru)) + (dv / (rv * rv)) * (dv / (rv * rv)) + (dt / (r_avg * r_avg)) * (dt / (r_avg * r_avg)));
    return k0 * (k0 - 1.0) / @max(k1, 1e-6);
}

fn meanStrandX(st: *const AnatStrand) f32 {
    var avg: f32 = 0;
    for (st.pts[0..st.n_pts]) |pt| avg += pt.x;
    return if (st.n_pts > 0) avg / @as(f32, @floatFromInt(st.n_pts)) else 0;
}

fn classifyPartMask(st: *const AnatStrand) u16 {
    const is_l = (meanStrandX(st) >= 0.0);
    const arm_b = spec.partBit(if (is_l) .arm_l else .arm_r);
    const hand_b = spec.partBit(if (is_l) .hand_l else .hand_r);
    const leg_b = spec.partBit(if (is_l) .leg_l else .leg_r);
    const foot_b = spec.partBit(if (is_l) .foot_l else .foot_r);
    const torso_b = spec.partBit(.torso);
    const hn_b = spec.partBit(.head_neck);
    const rules = [_]struct { mask: u16, keys: []const []const u8 }{
        .{ .mask = hn_b, .keys = &.{ "masseter", "temporalis", "buccal", "skull", "mandible" } },
        .{ .mask = hn_b | torso_b, .keys = &.{ "sternocleidomastoid", "trapezius_upper", "visceral" } },
        .{ .mask = hand_b, .keys = &.{"hand"} },
        .{ .mask = foot_b, .keys = &.{"foot"} },
        .{ .mask = torso_b | arm_b, .keys = &.{"deltoid"} },
        .{ .mask = arm_b | hand_b, .keys = &.{ "forearm", "brachioradialis" } },
        .{ .mask = arm_b, .keys = &.{ "biceps_brachii", "triceps", "humerus", "ulna", "radius" } },
        .{ .mask = torso_b | leg_b, .keys = &.{ "glute", "iliac_troch", "rectus_femoris", "sartorius", "tfl_itband", "biceps_femoris", "semitendinosus", "adductor" } },
        .{ .mask = leg_b | foot_b, .keys = &.{ "gastroc", "soleus", "tibialis", "fibularis" } },
        .{ .mask = leg_b, .keys = &.{ "femur", "femoris", "vastus", "sartorius", "adductor", "semitendinosus", "tfl_itband", "thigh", "tibia", "fibula", "patella" } },
    };
    for (rules) |r| {
        for (r.keys) |kw| if (std.mem.indexOf(u8, st.name, kw) != null) return r.mask;
    }
    return torso_b;
}

pub const AnatomyScene = struct {
    gpa: std.mem.Allocator,
    strands: std.ArrayList(AnatStrand) = .empty,
    pub fn init(gpa: std.mem.Allocator) AnatomyScene {
        return .{ .gpa = gpa };
    }
    pub fn deinit(self: *AnatomyScene) void {
        self.strands.deinit(self.gpa);
    }
    pub fn addStrand(self: *AnatomyScene, st_in: AnatStrand) !void {
        var st = st_in;
        if (st.part_mask == 0) st.part_mask = classifyPartMask(&st);
        try self.strands.append(self.gpa, st);
    }
    fn initStrand(name: []const u8, layer: AnatLayer, n_pts: usize, up_hint: Vec3, radial_segs: u8, skin_blend: f32, supports_skin: bool, visible: bool) AnatStrand {
        return .{ .name = name, .layer = layer, .n_pts = n_pts, .pts = undefined, .ru = undefined, .rv = undefined, .up_hint = up_hint, .radial_segs = radial_segs, .skin_blend = skin_blend, .supports_skin = supports_skin, .visible = visible };
    }
    pub fn addMuscle(self: *AnatomyScene, name: []const u8, p0: Vec3, pmid: Vec3, p1: Vec3, tendon_r: f32, belly_ru: f32, belly_rv: f32, tendon_start: f32, tendon_end: f32, up_hint: Vec3, vol_scale: f32) !void {
        const N: usize = 9;
        var st = initStrand(name, .muscle, N, up_hint, 8, 0.012, true, true);
        st.tendon_start = tendon_start;
        st.tendon_end = tendon_end;
        const belly_span = @max(tendon_end - tendon_start, 0.15);
        for (0..N) |i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N - 1));
            st.pts[i] = evalQuad(p0, pmid, p1, t);
            const env = @sin(clamp01((t - tendon_start) / belly_span) * std.math.pi);
            const bulge = std.math.pow(f32, @max(env, 0.0), 0.72) * vol_scale;
            st.ru[i] = tendon_r + (belly_ru - tendon_r) * bulge;
            st.rv[i] = tendon_r * 0.85 + (belly_rv - tendon_r * 0.85) * bulge;
        }
        try self.addStrand(st);
    }
    pub fn addBoneSeg(self: *AnatomyScene, name: []const u8, p0: Vec3, p1: Vec3, r0: f32, r_mid: f32, r1: f32, flat_ratio: f32, up_hint: Vec3) !void {
        const N: usize = 7;
        var st = initStrand(name, .bone, N, up_hint, 8, 0.005, true, true);
        for (0..N) |i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N - 1));
            st.pts[i] = lerpV(p0, p1, t);
            const end_flare = @max(0.0, 1.0 - @sin(t * std.math.pi) * 1.15);
            const r = r_mid + (lerp(r0, r1, t) - r_mid) * end_flare;
            st.ru[i] = r;
            st.rv[i] = r * flat_ratio;
        }
        try self.addStrand(st);
    }
    pub fn addFatPad(self: *AnatomyScene, name: []const u8, p0: Vec3, pmid: Vec3, p1: Vec3, ru: f32, rv: f32, up_hint: Vec3) !void {
        const N: usize = 7;
        var st = initStrand(name, .fat, N, up_hint, 8, 0.020, true, true);
        for (0..N) |i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N - 1));
            st.pts[i] = evalQuad(p0, pmid, p1, t);
            const s = 0.25 + 0.75 * std.math.pow(f32, @max(@sin(t * std.math.pi), 0.0), 0.65);
            st.ru[i] = ru * s;
            st.rv[i] = rv * s;
        }
        try self.addStrand(st);
    }
    pub fn addFasciaCore(self: *AnatomyScene, name: []const u8, pts_in: []const Vec3, ru_in: []const f32, rv_in: []const f32, up_hint: Vec3) !void {
        const n = @min(pts_in.len, MAX_STATIONS);
        var st = initStrand(name, .fat, n, up_hint, 6, 0.022, true, false);
        for (0..n) |i| {
            st.pts[i] = pts_in[i];
            st.ru[i] = ru_in[i];
            st.rv[i] = rv_in[i];
        }
        try self.addStrand(st);
    }
    pub fn addVessel(self: *AnatomyScene, name: []const u8, pts_in: []const Vec3, r_start: f32, r_end: f32) !void {
        const n = @min(pts_in.len, MAX_STATIONS);
        var st = initStrand(name, .vessel, n, Vec3.init(0, 0, 1), 6, 0.002, false, true);
        for (0..n) |i| {
            const t = if (n > 1) @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1)) else 0;
            st.pts[i] = pts_in[i];
            const r = lerp(r_start, r_end, t);
            st.ru[i] = r;
            st.rv[i] = r;
        }
        try self.addStrand(st);
    }
    pub fn buildTissueGrid(self: *const AnatomyScene, include_fat: bool) !TissueGrid {
        var segs: std.ArrayList(SdfSeg) = .empty;
        errdefer segs.deinit(self.gpa);
        var strands: std.ArrayList(SdfStrand) = .empty;
        errdefer strands.deinit(self.gpa);
        var y_min: f32 = 1e9;
        var y_max: f32 = -1e9;
        for (self.strands.items) |*st| {
            if (!st.supports_skin or (st.layer == .fat and st.visible and !include_fat) or st.n_pts < 2) continue;
            const seg_start: u32 = @intCast(segs.items.len);
            var sbmin = Vec3.init(1e9, 1e9, 1e9);
            var sbmax = Vec3.init(-1e9, -1e9, -1e9);
            var prev_v = Vec3{};
            for (0..st.n_pts - 1) |i| {
                const a = st.pts[i];
                const b = st.pts[i + 1];
                const d = b.sub(a);
                const tan = if (d.dot(d) > 1e-8) d.norm() else Vec3.init(0, 1, 0);
                const fr = stepTubeAxis(tan, if (i == 0) st.up_hint else prev_v, 1e-5);
                prev_v = fr.v;
                const rmax = @max(@max(st.ru[i], st.rv[i]), @max(st.ru[i + 1], st.rv[i + 1]));
                const rvec = Vec3.init(rmax, rmax, rmax);
                sbmin = vecMin(sbmin, vecMin(a, b).sub(rvec));
                sbmax = vecMax(sbmax, vecMax(a, b).add(rvec));
                try segs.append(self.gpa, .{ .a = a, .b = b, .u_ax = fr.u, .v_ax = fr.v, .ru_a = st.ru[i], .ru_b = st.ru[i + 1], .rv_a = st.rv[i], .rv_b = st.rv[i + 1] });
            }
            y_min = @min(y_min, sbmin.y - 0.05);
            y_max = @max(y_max, sbmax.y + 0.05);
            try strands.append(self.gpa, .{ .seg_start = seg_start, .seg_count = @intCast(st.n_pts - 1), .bmin = sbmin, .bmax = sbmax, .is_bone = (st.layer == .bone), .is_fascia = (st.layer == .fat and !st.visible), .is_fat_pad = (st.layer == .fat and st.visible), .part_mask = st.part_mask });
        }
        const y_inv = @as(f32, N_BANDS) / @max(y_max - y_min, 0.2);
        const counts = try self.gpa.alloc(u32, N_BANDS);
        @memset(counts, 0);
        for (strands.items) |*st| {
            for (bandIdx(st.bmin.y - Y_MARGIN, y_min, y_inv)..bandIdx(st.bmax.y + Y_MARGIN, y_min, y_inv) + 1) |ib| counts[ib] += 1;
        }
        const offsets = try self.gpa.alloc(u32, N_BANDS);
        var total: u32 = 0;
        for (0..N_BANDS) |ib| {
            offsets[ib] = total;
            total += counts[ib];
        }
        const items = try self.gpa.alloc(u32, total);
        var cursor: [N_BANDS]u32 = undefined;
        @memcpy(&cursor, offsets);
        for (strands.items, 0..) |*st, si| {
            for (bandIdx(st.bmin.y - Y_MARGIN, y_min, y_inv)..bandIdx(st.bmax.y + Y_MARGIN, y_min, y_inv) + 1) |ib| {
                items[cursor[ib]] = @intCast(si);
                cursor[ib] += 1;
            }
        }
        return .{ .gpa = self.gpa, .segs = segs, .strands = strands, .band_offsets = offsets, .band_counts = counts, .band_items = items, .y_min = y_min, .y_inv = y_inv };
    }
    pub fn meshLayers(self: *const AnatomyScene, out: *QuadMesh, mask: LayerMask, split_right_only: bool) !void {
        return self.meshLayersTraced(out, mask, split_right_only, null);
    }
    pub fn meshLayersTraced(self: *const AnatomyScene, out: *QuadMesh, mask: LayerMask, split_right_only: bool, fat_quad_ranges: ?[][2]u32) !void {
        const layer_regs = [4]Region{ .bone, .muscle, .fat, .vessel };
        const layer_on = [4]bool{ mask.bone, mask.muscle, mask.fat, mask.vessel };
        const full_mask: u16 = @intCast((@as(u32, 1) << spec.anat_part_count) - 1);
        var fat_idx: usize = 0;
        for (self.strands.items) |*st| {
            const li = @backingInt(st.layer);
            if (!st.visible or st.n_pts < 2 or !layer_on[li]) continue;
            if (split_right_only and meanStrandX(st) > 0.025) continue;
            const q_start: u32 = @intCast(out.quads.items.len);
            const pm = st.part_mask & full_mask;
            const p0_id: u8 = if (pm != 0) @intCast(@ctz(pm)) else 0;
            const pm2 = pm & (pm -% 1);
            const p1_id: u8 = if (pm2 != 0) @intCast(@ctz(pm2)) else p0_id;
            const nr: usize = @intCast(st.radial_segs);
            var rings: [MAX_STATIONS][12]u32 = undefined;
            std.debug.assert(nr <= 12);
            var prev_v = Vec3{};
            for (0..st.n_pts) |i| {
                const tan = (if (i == 0) st.pts[1].sub(st.pts[0]) else if (i == st.n_pts - 1) st.pts[i].sub(st.pts[i - 1]) else st.pts[i + 1].sub(st.pts[i - 1])).norm();
                const fr = stepTubeAxis(tan, if (i == 0) st.up_hint else prev_v, 1e-5);
                prev_v = fr.v;
                const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(st.n_pts - 1));
                for (0..nr) |k| {
                    const a = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, @floatFromInt(nr)));
                    const p = st.pts[i].add(fr.u.mul(@cos(a) * st.ru[i])).add(fr.v.mul(@sin(a) * st.rv[i]));
                    rings[i][k] = try out.addVert(.{ .pos = p, .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(nr)), t }, .bones = .{ p0_id, p1_id, 0, 0 }, .outline_w = if (st.layer == .vessel) 0.0005 else 0.0012, .spec = if (st.layer == .muscle) 0.7 else 0.35 });
                }
            }
            const base_reg = layer_regs[li];
            for (0..st.n_pts - 1) |i| {
                const t_mid = (@as(f32, @floatFromInt(i)) + 0.5) / @as(f32, @floatFromInt(st.n_pts - 1));
                const reg: Region = if (st.layer == .muscle and (t_mid < st.tendon_start or t_mid > st.tendon_end)) .tendon else base_reg;
                try out.bridgeClosed(rings[i][0..nr], rings[i + 1][0..nr], reg);
            }
            const cap0: Region = if (st.layer == .muscle and st.tendon_start > 0.01) .tendon else base_reg;
            const cap1: Region = if (st.layer == .muscle and st.tendon_end < 0.99) .tendon else cap0;
            const c0 = try out.addVert(.{ .pos = st.pts[0], .uv = .{ 0.5, 0 }, .bones = .{ p0_id, p1_id, 0, 0 }, .outline_w = 0.0008 });
            const c1 = try out.addVert(.{ .pos = st.pts[st.n_pts - 1], .uv = .{ 0.5, 1 }, .bones = .{ p0_id, p1_id, 0, 0 }, .outline_w = 0.0008 });
            var k: usize = 0;
            while (k + 1 < nr) : (k += 2) {
                const k2 = (k + 2) % nr;
                _ = try out.addQuad(.{ .v = .{ c0, rings[0][k2], rings[0][k + 1], rings[0][k] }, .region = cap0 });
                _ = try out.addQuad(.{ .v = .{ c1, rings[st.n_pts - 1][k], rings[st.n_pts - 1][k + 1], rings[st.n_pts - 1][k2] }, .region = cap1 });
            }
            if (st.layer == .fat) {
                if (fat_quad_ranges) |ranges| if (fat_idx < ranges.len) {
                    ranges[fat_idx] = .{ q_start, @as(u32, @intCast(out.quads.items.len)) - q_start };
                };
                fat_idx += 1;
            }
        }
    }
};
