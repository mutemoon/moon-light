//! Unified First-Principles 5-Layer Anatomical Tissue System (Single Source of Truth!).
//! Every real Bone (L1), Tendon & Muscle (L2), Subcutaneous Fat Pad (L3), Superficial Vein (L4),
//! and internal Deep Investing Fascia / Visceral Core is stored as an oriented elliptical swept strand (`AnatStrand`).
//! From this SINGLE representation we both:
//!   1) Generate crisp 3D inspectable anatomical meshes (with striated muscle fibers & pearlescent white tendons!)
//!   2) Build a 100% C1-continuous, grid-boundary-free Strand-AABB Tissue SDF (`TissueGrid`) that physically shrink-wraps L5 Skin!
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");
const Vec3 = math.Vec3;
const Region = spec.Region;
const QuadMesh = qm.QuadMesh;
const Vertex = qm.Vertex;

pub const AnatLayer = enum(u8) {
    bone = 0,
    muscle = 1, // includes proximal/distal tendons!
    fat = 2,
    vessel = 3,
};

pub const LayerMask = packed struct {
    bone: bool = true,
    muscle: bool = true,
    fat: bool = true,
    vessel: bool = true,
};

pub const MAX_STATIONS: usize = 12;

pub const AnatStrand = struct {
    name: []const u8,
    layer: AnatLayer,
    n_pts: usize,
    pts: [MAX_STATIONS]Vec3,
    ru: [MAX_STATIONS]f32, // half-width along `u` axis
    rv: [MAX_STATIONS]f32, // half-thickness along `v` axis
    up_hint: Vec3 = Vec3.init(0, 0, 1), // guides flat/anisotropic orientation (e.g. ribs, pectoralis, scapula)
    radial_segs: u8 = 8,
    /// For layer == .muscle: stations with t < tendon_start or t > tendon_end render as pearlescent white tendon!
    tendon_start: f32 = 0.0,
    tendon_end: f32 = 1.0,
    /// Smooth-union blending radius when contributing to the internal tissue SDF supporting L5 skin
    skin_blend: f32 = 0.012,
    /// Whether this strand physically pushes out L5 skin (true for bones/muscles/fat/fascia; false for thin vessels)
    supports_skin: bool = true,
    /// Whether this strand is meshed into visible L1-L4 visualization (false for internal deep fascia / visceral core)
    visible: bool = true,
    /// Bitmask of `spec.AnatPart` regions this strand belongs to (auto-classified on `addStrand` if 0).
    part_mask: u16 = 0,
};

/// Flattened oriented elliptical capsule segment extracted from `AnatStrand` (matches meshed 3D strand 1:1!).
pub const SdfSeg = struct {
    a: Vec3,
    b: Vec3,
    u_ax: Vec3,
    v_ax: Vec3,
    ru_a: f32,
    ru_b: f32,
    rv_a: f32,
    rv_b: f32,
};

/// Per-strand AABB wrapper so consecutive segments within ONE strand take exact `@min` (zero self-inflation!)
/// while distinct strands blend via C1-continuous, order-independent, compact-support Log-Sum-Exp!
pub const SdfStrand = struct {
    seg_start: u32,
    seg_count: u32,
    bmin: Vec3,
    bmax: Vec3,
    is_bone: bool,
    is_fascia: bool,
    /// Visible fat pad (display anatomy); the skin envelope uses a continuous thickness field instead.
    is_fat_pad: bool = false,
    part_mask: u16,
};

const N_BANDS: usize = 32;
/// Strictly larger than smooth cutoff (0.084m) + max skin gap (0.045m) so crossing ANY Y-band boundary
/// produces ZERO mathematical discontinuity (0.000000 difference vs brute-force over all strands)!
const Y_MARGIN: f32 = 0.145;
const SMOOTH_K: f32 = 0.014;
const SMOOTH_CUTOFF: f32 = SMOOTH_K * 6.0; // 0.084m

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

    pub fn eval(g: *const TissueGrid, p: Vec3) struct { d: f32, d_hard: f32, bone_prox: f32 } {
        return g.evalForParts(p, 0xFFFF);
    }

    pub fn evalForParts(g: *const TissueGrid, p: Vec3, part_mask: u16) struct { d: f32, d_hard: f32, bone_prox: f32 } {
        const fy = (p.y - g.y_min) * g.y_inv;
        const ib: usize = @intFromFloat(std.math.clamp(@floor(fy), 0, @as(f32, N_BANDS - 1)));
        const off = g.band_offsets[ib];
        const cnt = g.band_counts[ib];

        var d_hard: f32 = 1e6;
        var d_hard_solid: f32 = 1e6;
        var bone_min: f32 = 1e6;

        // Stack-allocated per-strand exact distances (zero heap alloc, typically 20..70 strands in a Y-band)
        var near_sd: [256]f32 = undefined;
        var near_n: usize = 0;

        if (cnt == 0) {
            for (g.strands.items) |*st| {
                if ((st.part_mask & part_mask) == 0) continue;
                const sd = strandDist(g, st, p);
                if (sd < d_hard) d_hard = sd;
                if (!st.is_fascia and sd < d_hard_solid) d_hard_solid = sd;
                if (st.is_bone and sd < bone_min) bone_min = sd;
            }
            const bp0 = std.math.clamp(1.0 - (bone_min - d_hard_solid) / 0.018, 0.0, 1.0);
            return .{ .d = d_hard, .d_hard = d_hard_solid, .bone_prox = bp0 };
        }

        // Exact order-independent Strand-AABB pruned pass over conservative Y-band!
        for (g.band_items[off .. off + cnt]) |sid| {
            const st = &g.strands.items[sid];
            if ((st.part_mask & part_mask) == 0) continue;
            const bd = aabbDist(st.bmin, st.bmax, p);
            if (bd > 0.125) continue;
            const sd = strandDist(g, st, p);
            if (sd < d_hard) d_hard = sd;
            if (!st.is_fascia and sd < d_hard_solid) d_hard_solid = sd;
            if (st.is_bone and sd < bone_min) bone_min = sd;
            if (near_n < near_sd.len) {
                near_sd[near_n] = sd;
                near_n += 1;
            }
        }

        // Order-independent, C1-smooth, compact-support Log-Sum-Exp fascial envelope across distinct strands!
        var sum_w: f32 = 0.0;
        for (near_sd[0..near_n]) |sd| {
            const diff = sd - d_hard;
            if (diff < SMOOTH_CUTOFF) {
                const u = diff / SMOOTH_CUTOFF;
                const taper = (1.0 - u) * (1.0 - u); // C1 zero at diff == SMOOTH_CUTOFF!
                sum_w += @exp(-diff / SMOOTH_K) * taper;
            }
        }
        const d_smooth = d_hard - SMOOTH_K * @log(@max(sum_w, 1.0));
        // Hard non-penetration distance covers ALL visible L1-L3 bones/muscles/fat (never lets any tissue poke through!)
        const dh = if (d_hard_solid < 1e5) d_hard_solid else d_hard;
        const bp = std.math.clamp(1.0 - (bone_min - dh) / 0.018, 0.0, 1.0);
        return .{ .d = d_smooth, .d_hard = dh, .bone_prox = bp };
    }

    /// Deep-tissue envelope for the skin: bones, muscles and deep fascia only (visible fat pads excluded), distinct
    /// strands joined by a Log-Sum-Exp smooth union of radius `k` (thick subcutaneous fat bridges wider valleys).
    /// `d` is the smoothed distance, `d_hard` the exact nearest distance (non-penetration).
    pub fn evalEnvelope(g: *const TissueGrid, p: Vec3, part_mask: u16, k_in: f32) struct { d: f32, d_hard: f32 } {
        const k = std.math.clamp(k_in, 0.004, 0.016);
        const cutoff = k * 6.0;
        const fy = (p.y - g.y_min) * g.y_inv;
        const ib: usize = @intFromFloat(std.math.clamp(@floor(fy), 0, @as(f32, N_BANDS - 1)));
        const items = if (g.band_counts[ib] == 0) null else g.band_items[g.band_offsets[ib] .. g.band_offsets[ib] + g.band_counts[ib]];
        var near_sd: [256]f32 = undefined;
        var near_n: usize = 0;
        var d_hard: f32 = 1e6;
        const n_all = if (items) |it| it.len else g.strands.items.len;
        for (0..n_all) |ii| {
            const sid = if (items) |it| it[ii] else @as(u32, @intCast(ii));
            const st = &g.strands.items[sid];
            if (st.is_fat_pad or (st.part_mask & part_mask) == 0) continue;
            if (aabbDist(st.bmin, st.bmax, p) > 0.125) continue;
            const sd = strandDist(g, st, p);
            if (sd < d_hard) d_hard = sd;
            if (near_n < near_sd.len) {
                near_sd[near_n] = sd;
                near_n += 1;
            }
        }
        if (d_hard > 1e5) return .{ .d = d_hard, .d_hard = d_hard };
        var sum_w: f32 = 0.0;
        for (near_sd[0..near_n]) |sd| {
            const diff = sd - d_hard;
            if (diff < cutoff) {
                const u = diff / cutoff;
                sum_w += @exp(-diff / k) * (1.0 - u) * (1.0 - u);
            }
        }
        return .{ .d = d_hard - k * @log(@max(sum_w, 1.0)), .d_hard = d_hard };
    }

    pub fn gradHard(g: *const TissueGrid, p: Vec3) Vec3 {
        const e: f32 = 0.0015;
        const dx = g.eval(Vec3.init(p.x + e, p.y, p.z)).d_hard - g.eval(Vec3.init(p.x - e, p.y, p.z)).d_hard;
        const dy = g.eval(Vec3.init(p.x, p.y + e, p.z)).d_hard - g.eval(Vec3.init(p.x, p.y - e, p.z)).d_hard;
        const dz = g.eval(Vec3.init(p.x, p.y, p.z + e)).d_hard - g.eval(Vec3.init(p.x, p.y, p.z - e)).d_hard;
        const v = Vec3.init(dx, dy, dz);
        return if (v.dot(v) > 1e-12) v.norm() else Vec3.init(0, 1, 0);
    }

    pub fn grad(g: *const TissueGrid, p: Vec3) Vec3 {
        const e: f32 = 0.0020;
        const dx = g.eval(Vec3.init(p.x + e, p.y, p.z)).d - g.eval(Vec3.init(p.x - e, p.y, p.z)).d;
        const dy = g.eval(Vec3.init(p.x, p.y + e, p.z)).d - g.eval(Vec3.init(p.x, p.y - e, p.z)).d;
        const dz = g.eval(Vec3.init(p.x, p.y, p.z + e)).d - g.eval(Vec3.init(p.x, p.y, p.z - e)).d;
        const v = Vec3.init(dx, dy, dz);
        return if (v.dot(v) > 1e-12) v.norm() else Vec3.init(0, 1, 0);
    }
};

inline fn aabbDist(bmin: Vec3, bmax: Vec3, p: Vec3) f32 {
    const dx = @max(@max(bmin.x - p.x, 0.0), p.x - bmax.x);
    const dy = @max(@max(bmin.y - p.y, 0.0), p.y - bmax.y);
    const dz = @max(@max(bmin.z - p.z, 0.0), p.z - bmax.z);
    return @sqrt(dx * dx + dy * dy + dz * dz);
}

inline fn strandDist(g: *const TissueGrid, st: *const SdfStrand, p: Vec3) f32 {
    var best: f32 = 1e6;
    const slice = g.segs.items[st.seg_start .. st.seg_start + st.seg_count];
    for (slice) |*s| {
        const sd = segDist(s, p);
        if (sd < best) best = sd;
    }
    return best;
}

/// Exact-on-axes C1-smooth anisotropic elliptical capsule distance (matches meshed 3D elliptical tube!).
fn segDist(s: *const SdfSeg, p: Vec3) f32 {
    const ab = s.b.sub(s.a);
    const ab2 = ab.dot(ab);
    const t = if (ab2 > 1e-8) std.math.clamp(p.sub(s.a).dot(ab) / ab2, 0.0, 1.0) else 0.0;
    const closest = s.a.add(ab.mul(t));
    const rel = p.sub(closest);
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

fn classifyPartMask(st: *const AnatStrand) u16 {
    var avg_x: f32 = 0;
    for (0..st.n_pts) |i| avg_x += st.pts[i].x;
    if (st.n_pts > 0) avg_x /= @as(f32, @floatFromInt(st.n_pts));
    const is_l = (avg_x >= 0.0);
    const arm_p: spec.AnatPart = if (is_l) .arm_l else .arm_r;
    const hand_p: spec.AnatPart = if (is_l) .hand_l else .hand_r;
    const leg_p: spec.AnatPart = if (is_l) .leg_l else .leg_r;
    const foot_p: spec.AnatPart = if (is_l) .foot_l else .foot_r;
    const n = st.name;

    if (std.mem.indexOf(u8, n, "masseter") != null or
        std.mem.indexOf(u8, n, "temporalis") != null or
        std.mem.indexOf(u8, n, "buccal") != null or
        std.mem.indexOf(u8, n, "skull") != null or
        std.mem.indexOf(u8, n, "mandible") != null)
        return spec.partBit(.head_neck);

    if (std.mem.indexOf(u8, n, "sternocleidomastoid") != null or
        std.mem.indexOf(u8, n, "trapezius_upper") != null or
        std.mem.indexOf(u8, n, "visceral") != null)
        return spec.partBit(.head_neck) | spec.partBit(.torso);

    if (std.mem.indexOf(u8, n, "hand") != null)
        return spec.partBit(hand_p);

    if (std.mem.indexOf(u8, n, "foot") != null)
        return spec.partBit(foot_p);

    if (std.mem.indexOf(u8, n, "deltoid") != null)
        return spec.partBit(.torso) | spec.partBit(arm_p);

    if (std.mem.indexOf(u8, n, "forearm") != null or std.mem.indexOf(u8, n, "brachioradialis") != null)
        return spec.partBit(arm_p) | spec.partBit(hand_p);

    if (std.mem.indexOf(u8, n, "biceps_brachii") != null or
        std.mem.indexOf(u8, n, "triceps") != null or
        std.mem.indexOf(u8, n, "humerus") != null or
        std.mem.indexOf(u8, n, "ulna") != null or
        std.mem.indexOf(u8, n, "radius") != null)
        return spec.partBit(arm_p);

    if (std.mem.indexOf(u8, n, "glute") != null or
        std.mem.indexOf(u8, n, "iliac_troch") != null or
        std.mem.indexOf(u8, n, "rectus_femoris") != null or
        std.mem.indexOf(u8, n, "sartorius") != null or
        std.mem.indexOf(u8, n, "tfl_itband") != null or
        std.mem.indexOf(u8, n, "biceps_femoris") != null or
        std.mem.indexOf(u8, n, "semitendinosus") != null or
        std.mem.indexOf(u8, n, "adductor") != null)
        return spec.partBit(.torso) | spec.partBit(leg_p);

    if (std.mem.indexOf(u8, n, "gastroc") != null or
        std.mem.indexOf(u8, n, "soleus") != null or
        std.mem.indexOf(u8, n, "tibialis") != null or
        std.mem.indexOf(u8, n, "fibularis") != null)
        return spec.partBit(leg_p) | spec.partBit(foot_p);

    if (std.mem.indexOf(u8, n, "femur") != null or
        std.mem.indexOf(u8, n, "femoris") != null or
        std.mem.indexOf(u8, n, "vastus") != null or
        std.mem.indexOf(u8, n, "sartorius") != null or
        std.mem.indexOf(u8, n, "adductor") != null or
        std.mem.indexOf(u8, n, "semitendinosus") != null or
        std.mem.indexOf(u8, n, "tfl_itband") != null or
        std.mem.indexOf(u8, n, "thigh") != null or
        std.mem.indexOf(u8, n, "tibia") != null or
        std.mem.indexOf(u8, n, "fibula") != null or
        std.mem.indexOf(u8, n, "patella") != null)
        return spec.partBit(leg_p);

    return spec.partBit(.torso);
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

    /// Helper: builds a smooth quadratic-Bezier anatomical muscle strand (tendon -> striated belly -> tendon)!
    pub fn addMuscle(
        self: *AnatomyScene,
        name: []const u8,
        p0: Vec3,
        pmid: Vec3,
        p1: Vec3,
        tendon_r: f32,
        belly_ru: f32,
        belly_rv: f32,
        tendon_start: f32,
        tendon_end: f32,
        up_hint: Vec3,
        vol_scale: f32,
    ) !void {
        const N: usize = 9;
        var st: AnatStrand = .{
            .name = name,
            .layer = .muscle,
            .n_pts = N,
            .pts = undefined,
            .ru = undefined,
            .rv = undefined,
            .up_hint = up_hint,
            .radial_segs = 8,
            .tendon_start = tendon_start,
            .tendon_end = tendon_end,
            .skin_blend = 0.012,
            .supports_skin = true,
            .visible = true,
        };
        for (0..N) |i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N - 1));
            const u = 1.0 - t;
            st.pts[i] = p0.mul(u * u).add(pmid.mul(2.0 * u * t)).add(p1.mul(t * t));
            const belly_span = @max(tendon_end - tendon_start, 0.15);
            const bt = std.math.clamp((t - tendon_start) / belly_span, 0.0, 1.0);
            const env = @sin(bt * std.math.pi);
            const bulge = std.math.pow(f32, @max(env, 0.0), 0.72) * vol_scale;
            st.ru[i] = tendon_r + (belly_ru - tendon_r) * bulge;
            st.rv[i] = tendon_r * 0.85 + (belly_rv - tendon_r * 0.85) * bulge;
        }
        try self.addStrand(st);
    }

    pub fn addBoneSeg(
        self: *AnatomyScene,
        name: []const u8,
        p0: Vec3,
        p1: Vec3,
        r0: f32,
        r_mid: f32,
        r1: f32,
        flat_ratio: f32,
        up_hint: Vec3,
    ) !void {
        const N: usize = 7;
        var st: AnatStrand = .{
            .name = name,
            .layer = .bone,
            .n_pts = N,
            .pts = undefined,
            .ru = undefined,
            .rv = undefined,
            .up_hint = up_hint,
            .radial_segs = 8,
            .skin_blend = 0.005,
            .supports_skin = true,
            .visible = true,
        };
        for (0..N) |i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N - 1));
            st.pts[i] = p0.mul(1 - t).add(p1.mul(t));
            const end_flare = @max(0.0, 1.0 - @sin(t * std.math.pi) * 1.15);
            const r_end = r0 * (1 - t) + r1 * t;
            const r = r_mid + (r_end - r_mid) * end_flare;
            st.ru[i] = r;
            st.rv[i] = r * flat_ratio;
        }
        try self.addStrand(st);
    }

    pub fn addFatPad(
        self: *AnatomyScene,
        name: []const u8,
        p0: Vec3,
        pmid: Vec3,
        p1: Vec3,
        ru: f32,
        rv: f32,
        up_hint: Vec3,
    ) !void {
        const N: usize = 7;
        var st: AnatStrand = .{
            .name = name,
            .layer = .fat,
            .n_pts = N,
            .pts = undefined,
            .ru = undefined,
            .rv = undefined,
            .up_hint = up_hint,
            .radial_segs = 8,
            .skin_blend = 0.020,
            .supports_skin = true,
            .visible = true,
        };
        for (0..N) |i| {
            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(N - 1));
            const u = 1.0 - t;
            st.pts[i] = p0.mul(u * u).add(pmid.mul(2.0 * u * t)).add(p1.mul(t * t));
            const env = @sin(t * std.math.pi);
            const s = 0.25 + 0.75 * std.math.pow(f32, @max(env, 0.0), 0.65);
            st.ru[i] = ru * s;
            st.rv[i] = rv * s;
        }
        try self.addStrand(st);
    }

    /// Deep Investing Fascia / Visceral Cavity Core: anatomically fills thoracic/abdominal/pelvic cavities
    /// so L5 skin bridges smoothly across inter-costal & inter-muscular gaps without rendering visual clutter!
    pub fn addFasciaCore(
        self: *AnatomyScene,
        name: []const u8,
        pts_in: []const Vec3,
        ru_in: []const f32,
        rv_in: []const f32,
        up_hint: Vec3,
    ) !void {
        const n = @min(pts_in.len, MAX_STATIONS);
        var st: AnatStrand = .{
            .name = name,
            .layer = .fat,
            .n_pts = n,
            .pts = undefined,
            .ru = undefined,
            .rv = undefined,
            .up_hint = up_hint,
            .radial_segs = 6,
            .skin_blend = 0.022,
            .supports_skin = true,
            .visible = false,
        };
        for (0..n) |i| {
            st.pts[i] = pts_in[i];
            st.ru[i] = ru_in[i];
            st.rv[i] = rv_in[i];
        }
        try self.addStrand(st);
    }

    pub fn addVessel(
        self: *AnatomyScene,
        name: []const u8,
        pts_in: []const Vec3,
        r_start: f32,
        r_end: f32,
    ) !void {
        const n = @min(pts_in.len, MAX_STATIONS);
        var st: AnatStrand = .{
            .name = name,
            .layer = .vessel,
            .n_pts = n,
            .pts = undefined,
            .ru = undefined,
            .rv = undefined,
            .up_hint = Vec3.init(0, 0, 1),
            .radial_segs = 6,
            .skin_blend = 0.002,
            .supports_skin = false,
            .visible = true,
        };
        for (0..n) |i| {
            const t = if (n > 1) @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1)) else 0;
            st.pts[i] = pts_in[i];
            const r = r_start + (r_end - r_start) * t;
            st.ru[i] = r;
            st.rv[i] = r;
        }
        try self.addStrand(st);
    }

    /// Compiles all `supports_skin` internal strands (L1 Bones + L2 Muscles/Tendons + L3 Fat + Deep Fascia Core)
    /// into a 100% C1-continuous, grid-boundary-free Strand-AABB Tissue SDF!
    pub fn buildTissueGrid(self: *const AnatomyScene, include_fat: bool) !TissueGrid {
        var segs: std.ArrayList(SdfSeg) = .empty;
        errdefer segs.deinit(self.gpa);
        var strands: std.ArrayList(SdfStrand) = .empty;
        errdefer strands.deinit(self.gpa);

        var y_min: f32 = 1e9;
        var y_max: f32 = -1e9;

        for (self.strands.items) |*st| {
            if (!st.supports_skin) continue;
            if (st.layer == .fat and st.visible and !include_fat) continue;
            if (st.n_pts < 2) continue;

            const seg_start: u32 = @intCast(segs.items.len);
            var sbmin = Vec3.init(1e9, 1e9, 1e9);
            var sbmax = Vec3.init(-1e9, -1e9, -1e9);

            // Use the EXACT same parallel-transport frame as `meshLayers()` so SDF ellipsoids match 3D meshes 1:1!
            var prev_v = Vec3{};
            for (0..st.n_pts - 1) |i| {
                const a = st.pts[i];
                const b = st.pts[i + 1];
                const d = b.sub(a);
                const tan = if (d.dot(d) > 1e-8) d.norm() else Vec3.init(0, 1, 0);
                var v_ax = if (i == 0)
                    st.up_hint.sub(tan.mul(st.up_hint.dot(tan)))
                else
                    prev_v.sub(tan.mul(prev_v.dot(tan)));
                if (v_ax.dot(v_ax) < 1e-5) {
                    const alt = if (@abs(tan.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(1, 0, 0);
                    v_ax = alt.sub(tan.mul(alt.dot(tan)));
                }
                v_ax = v_ax.norm();
                prev_v = v_ax;
                const u_ax = v_ax.cross(tan).norm();

                const rmax = @max(@max(st.ru[i], st.rv[i]), @max(st.ru[i + 1], st.rv[i + 1]));
                sbmin.x = @min(sbmin.x, @min(a.x, b.x) - rmax);
                sbmin.y = @min(sbmin.y, @min(a.y, b.y) - rmax);
                sbmin.z = @min(sbmin.z, @min(a.z, b.z) - rmax);
                sbmax.x = @max(sbmax.x, @max(a.x, b.x) + rmax);
                sbmax.y = @max(sbmax.y, @max(a.y, b.y) + rmax);
                sbmax.z = @max(sbmax.z, @max(a.z, b.z) + rmax);

                try segs.append(self.gpa, .{
                    .a = a,
                    .b = b,
                    .u_ax = u_ax,
                    .v_ax = v_ax,
                    .ru_a = st.ru[i],
                    .ru_b = st.ru[i + 1],
                    .rv_a = st.rv[i],
                    .rv_b = st.rv[i + 1],
                });
            }

            y_min = @min(y_min, sbmin.y - 0.05);
            y_max = @max(y_max, sbmax.y + 0.05);
            try strands.append(self.gpa, .{
                .seg_start = seg_start,
                .seg_count = @intCast(st.n_pts - 1),
                .bmin = sbmin,
                .bmax = sbmax,
                .is_bone = (st.layer == .bone),
                .is_fascia = (st.layer == .fat and !st.visible),
                .is_fat_pad = (st.layer == .fat and st.visible),
                .part_mask = st.part_mask,
            });
        }

        const y_span = @max(y_max - y_min, 0.2);
        const y_inv = @as(f32, N_BANDS) / y_span;

        const counts = try self.gpa.alloc(u32, N_BANDS);
        @memset(counts, 0);
        for (strands.items) |*st| {
            const b0: usize = @intFromFloat(std.math.clamp(@floor((st.bmin.y - Y_MARGIN - y_min) * y_inv), 0, @as(f32, N_BANDS - 1)));
            const b1: usize = @intFromFloat(std.math.clamp(@floor((st.bmax.y + Y_MARGIN - y_min) * y_inv), 0, @as(f32, N_BANDS - 1)));
            for (b0..b1 + 1) |ib| counts[ib] += 1;
        }

        const offsets = try self.gpa.alloc(u32, N_BANDS);
        var total: u32 = 0;
        for (0..N_BANDS) |ib| {
            offsets[ib] = total;
            total += counts[ib];
        }
        const items = try self.gpa.alloc(u32, total);
        const cursor = try self.gpa.alloc(u32, N_BANDS);
        defer self.gpa.free(cursor);
        @memcpy(cursor, offsets);

        for (strands.items, 0..) |*st, si| {
            const b0: usize = @intFromFloat(std.math.clamp(@floor((st.bmin.y - Y_MARGIN - y_min) * y_inv), 0, @as(f32, N_BANDS - 1)));
            const b1: usize = @intFromFloat(std.math.clamp(@floor((st.bmax.y + Y_MARGIN - y_min) * y_inv), 0, @as(f32, N_BANDS - 1)));
            for (b0..b1 + 1) |ib| {
                items[cursor[ib]] = @intCast(si);
                cursor[ib] += 1;
            }
        }

        return .{
            .gpa = self.gpa,
            .segs = segs,
            .strands = strands,
            .band_offsets = offsets,
            .band_counts = counts,
            .band_items = items,
            .y_min = y_min,
            .y_inv = y_inv,
        };
    }

    /// Meshes selected visible anatomical layers (L1 Bones / L2 Muscles+Tendons / L3 Fat / L4 Vessels) into clean 3D Quads!
    pub fn meshLayers(self: *const AnatomyScene, out: *QuadMesh, mask: LayerMask, split_right_only: bool) !void {
        return self.meshLayersTraced(out, mask, split_right_only, null);
    }

    pub fn meshLayersTraced(
        self: *const AnatomyScene,
        out: *QuadMesh,
        mask: LayerMask,
        split_right_only: bool,
        fat_quad_ranges: ?[][2]u32,
    ) !void {
        var fat_idx: usize = 0;
        for (self.strands.items) |*st| {
            if (!st.visible) continue;
            const on = switch (st.layer) {
                .bone => mask.bone,
                .muscle => mask.muscle,
                .fat => mask.fat,
                .vessel => mask.vessel,
            };
            if (!on or st.n_pts < 2) continue;

            const q_start: u32 = @intCast(out.quads.items.len);

            if (split_right_only) {
                var avg_x: f32 = 0;
                for (0..st.n_pts) |i| avg_x += st.pts[i].x;
                avg_x /= @as(f32, @floatFromInt(st.n_pts));
                if (avg_x > 0.025) continue;
            }

            // Extract primary & optional secondary anatomical part IDs for part-isolated BVH tagging!
            var p0_id: u8 = 0;
            var p1_id: u8 = 255;
            var found_p0 = false;
            for (0..spec.anat_part_count) |pi| {
                if ((st.part_mask & (@as(u16, 1) << @intCast(pi))) != 0) {
                    if (!found_p0) {
                        p0_id = @intCast(pi);
                        found_p0 = true;
                    } else if (p1_id == 255) {
                        p1_id = @intCast(pi);
                    }
                }
            }
            if (p1_id == 255) p1_id = p0_id;

            const nr: usize = @intCast(st.radial_segs);
            var rings: [MAX_STATIONS][12]u32 = undefined;
            std.debug.assert(nr <= 12);

            var prev_v = Vec3{};
            for (0..st.n_pts) |i| {
                const tan = if (i == 0)
                    st.pts[1].sub(st.pts[0]).norm()
                else if (i == st.n_pts - 1)
                    st.pts[i].sub(st.pts[i - 1]).norm()
                else
                    st.pts[i + 1].sub(st.pts[i - 1]).norm();

                var v_ax = if (i == 0)
                    st.up_hint.sub(tan.mul(st.up_hint.dot(tan)))
                else
                    prev_v.sub(tan.mul(prev_v.dot(tan)));
                if (v_ax.dot(v_ax) < 1e-5) {
                    const alt = if (@abs(tan.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(1, 0, 0);
                    v_ax = alt.sub(tan.mul(alt.dot(tan)));
                }
                v_ax = v_ax.norm();
                prev_v = v_ax;
                const u_ax = v_ax.cross(tan).norm();

                const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(st.n_pts - 1));
                for (0..nr) |k| {
                    const a = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, @floatFromInt(nr)));
                    const p = st.pts[i].add(u_ax.mul(@cos(a) * st.ru[i])).add(v_ax.mul(@sin(a) * st.rv[i]));
                    rings[i][k] = try out.addVert(.{
                        .pos = p,
                        .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(nr)), t },
                        .bones = .{ p0_id, p1_id, 0, 0 },
                        .outline_w = if (st.layer == .vessel) 0.0005 else 0.0012,
                        .spec = if (st.layer == .muscle) 0.7 else 0.35,
                    });
                }
            }

            for (0..st.n_pts - 1) |i| {
                const t_mid = (@as(f32, @floatFromInt(i)) + 0.5) / @as(f32, @floatFromInt(st.n_pts - 1));
                const reg: Region = switch (st.layer) {
                    .bone => .bone,
                    .fat => .fat,
                    .vessel => .vessel,
                    .muscle => if (t_mid < st.tendon_start or t_mid > st.tendon_end) .tendon else .muscle,
                };
                try out.bridgeClosed(rings[i][0..nr], rings[i + 1][0..nr], reg);
            }

            const cap_reg_0: Region = if (st.layer == .muscle and st.tendon_start > 0.01) .tendon else switch (st.layer) {
                .bone => .bone,
                .muscle => .muscle,
                .fat => .fat,
                .vessel => .vessel,
            };
            const cap_reg_1: Region = if (st.layer == .muscle and st.tendon_end < 0.99) .tendon else cap_reg_0;

            const c0 = try out.addVert(.{ .pos = st.pts[0], .uv = .{ 0.5, 0 }, .bones = .{ p0_id, p1_id, 0, 0 }, .outline_w = 0.0008 });
            const c1 = try out.addVert(.{ .pos = st.pts[st.n_pts - 1], .uv = .{ 0.5, 1 }, .bones = .{ p0_id, p1_id, 0, 0 }, .outline_w = 0.0008 });
            var k: usize = 0;
            while (k + 1 < nr) : (k += 2) {
                const k2 = (k + 2) % nr;
                _ = try out.addQuad(.{ .v = .{ c0, rings[0][k2], rings[0][k + 1], rings[0][k] }, .region = cap_reg_0 });
                _ = try out.addQuad(.{ .v = .{ c1, rings[st.n_pts - 1][k], rings[st.n_pts - 1][k + 1], rings[st.n_pts - 1][k2] }, .region = cap_reg_1 });
            }
            if (st.layer == .fat) {
                if (fat_quad_ranges) |ranges| {
                    if (fat_idx < ranges.len) {
                        ranges[fat_idx] = .{ q_start, @as(u32, @intCast(out.quads.items.len)) - q_start };
                    }
                    fat_idx += 1;
                }
            }
        }
    }
};
