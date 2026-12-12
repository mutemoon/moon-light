const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const sys = @import("../system.zig");
const bvh_mod = @import("../bvh.zig");
const ba = @import("../anchors.zig");
const trace_mod = @import("../trace.zig");

pub const Vec3 = math.Vec3;
pub const CharSpec = spec.CharSpec;
pub const AnatPart = spec.AnatPart;
pub const Region = spec.Region;
pub const QuadMesh = qm.QuadMesh;
pub const AnatomyScene = sys.AnatomyScene;
pub const LandmarkAtlas = ansur.LandmarkAtlas;
pub const OsteoAnchors = ba.OsteoAnchors;
pub const BoneCortexSnapper = ba.BoneCortexSnapper;
pub const LayerSurface = bvh_mod.PartBarrierBvh;
pub const AttachmentAudit = ba.AttachmentAudit;
pub const TendonKind = ba.TendonKind;
pub const MuscleRegion = trace_mod.MuscleRegionId;

pub fn v3(x: f32, y: f32, z: f32) Vec3 {
    return Vec3.init(x, y, z);
}

pub fn dir3(x: f32, y: f32, z: f32) Vec3 {
    return safeNorm(Vec3.init(x, y, z), Vec3.init(0, 0, 1));
}

pub fn mixDir(a: Vec3, wa: f32, b: Vec3, wb: f32) Vec3 {
    return safeNorm(a.mul(wa).add(b.mul(wb)), a);
}

pub fn mixDir3(a: Vec3, wa: f32, b: Vec3, wb: f32, c: Vec3, wc: f32) Vec3 {
    return safeNorm(a.mul(wa).add(b.mul(wb)).add(c.mul(wc)), a);
}

pub fn offK(p: Vec3, k: f32, dx: f32, dy: f32, dz: f32) Vec3 {
    return p.add(Vec3.init(dx * k, dy * k, dz * k));
}

pub fn off1(p: Vec3, a: Vec3, da: f32) Vec3 {
    return p.add(a.mul(da));
}

pub fn off2(p: Vec3, a: Vec3, da: f32, b: Vec3, db: f32) Vec3 {
    return p.add(a.mul(da)).add(b.mul(db));
}

pub fn off3(p: Vec3, a: Vec3, da: f32, b: Vec3, db: f32, c: Vec3, dc: f32) Vec3 {
    return p.add(a.mul(da)).add(b.mul(db)).add(c.mul(dc));
}

pub fn evalProfileCurve(vals: []const f32, u: f32) f32 {
    if (vals.len == 0) return 0.0;
    if (vals.len == 1) return vals[0];
    const f = clamp01(u) * @as(f32, @floatFromInt(vals.len - 1));
    const idx: usize = @min(@as(usize, @intFromFloat(@floor(f))), vals.len - 2);
    return lerp(vals[idx], vals[idx + 1], f - @as(f32, @floatFromInt(idx)));
}

pub fn pennationShaderVal(p: PennationType) f32 {
    return switch (p) {
        .fusiform => 0.0,
        .unipennate => 0.33,
        .bipennate => 0.66,
        .multipennate => 1.0,
    };
}

pub fn defaultMuscleTone(name: []const u8) f32 {
    const h = std.hash.Wyhash.hash(0xA4A701, name);
    return 0.28 + 0.56 * (@as(f32, @floatFromInt(h & 0xFF)) / 255.0);
}

pub fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0.0, 1.0);
}

pub fn smoothstep(e0: f32, e1: f32, x: f32) f32 {
    const d = e1 - e0;
    if (@abs(d) < 1e-6) return if (x >= e1) 1.0 else 0.0;
    const t = clamp01((x - e0) / d);
    return t * t * (3.0 - 2.0 * t);
}

pub fn lerp(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}

pub fn lerpV(a: Vec3, b: Vec3, t: f32) Vec3 {
    return a.mul(1.0 - t).add(b.mul(t));
}

pub fn vecLen(v: Vec3) f32 {
    return @sqrt(v.dot(v));
}

pub fn safeNorm(v: Vec3, fallback: Vec3) Vec3 {
    const l2 = v.dot(v);
    return if (l2 > 1e-12) v.mul(1.0 / @sqrt(l2)) else fallback;
}

pub fn projectPerp(v: Vec3, axis: Vec3) Vec3 {
    return v.sub(axis.mul(v.dot(axis)));
}

pub fn bezierMidCtrl(p0: Vec3, p_mid_on: Vec3, p1: Vec3) Vec3 {
    return p_mid_on.mul(2.0).sub(p0.add(p1).mul(0.5));
}

pub fn evalQuadBezier(p0: Vec3, pm: Vec3, p1: Vec3, t: f32) Vec3 {
    const om = 1.0 - t;
    return p0.mul(om * om).add(pm.mul(2.0 * om * t)).add(p1.mul(t * t));
}

pub inline fn gridDiffNormal(grid: *const [33][29]Vec3, nu: usize, nv: usize, iu: usize, iv: usize, flip: bool) Vec3 {
    const du = grid[@min(iu + 1, nu)][iv].sub(grid[if (iu > 0) iu - 1 else 0][iv]);
    const dv = grid[iu][@min(iv + 1, nv)].sub(grid[iu][if (iv > 0) iv - 1 else 0]);
    return if (flip) dv.cross(du) else du.cross(dv);
}

pub inline fn spineTangent(pts: []const Vec3, i: usize, fallback: Vec3) Vec3 {
    const raw = if (i == 0)
        pts[1].sub(pts[0])
    else if (i + 1 == pts.len)
        pts[i].sub(pts[i - 1])
    else
        pts[i + 1].sub(pts[i - 1]);
    return safeNorm(raw, fallback);
}

pub fn stepSpineFrame(tan: Vec3, out_hint: Vec3, prev_v_opt: ?Vec3) struct { u: Vec3, v: Vec3 } {
    var v_ax = projectPerp(out_hint, tan);
    if (v_ax.dot(v_ax) < 1e-5) {
        v_ax = if (prev_v_opt) |pv| projectPerp(pv, tan) else Vec3.init(0, 0, 1);
        if (v_ax.dot(v_ax) < 1e-5) {
            const alt = if (@abs(tan.z) < 0.9) Vec3.init(0, 0, 1) else Vec3.init(1, 0, 0);
            v_ax = projectPerp(alt, tan);
        }
    }
    v_ax = v_ax.norm();
    if (prev_v_opt) |pv| {
        if (v_ax.dot(pv) < 0.0) v_ax = v_ax.mul(-1.0);
    }
    return .{ .u = safeNorm(v_ax.cross(tan), Vec3.init(1, 0, 0)), .v = v_ax };
}

pub inline fn evalMtj(t: f32, skew: f32, t_mtj0: f32, t_mtj1: f32, feather: f32) f32 {
    const m0 = 1.0 - smoothstep(t_mtj0 - feather * 0.5, t_mtj0 + feather * 0.65, t + skew * 0.4);
    const m1 = smoothstep(t_mtj1 - feather * 0.65, t_mtj1 + feather * 0.5, t + skew);
    return clamp01(@max(m0, m1));
}

pub fn PointBuf(comptime cap: usize) type {
    return struct {
        const Self = @This();
        pts: [cap]Vec3 = undefined,
        len: u8 = 0,

        pub fn fromSlice(items: []const Vec3) Self {
            var out: Self = .{};
            const n = @min(items.len, cap);
            for (0..n) |i| out.pts[i] = items[i];
            out.len = @intCast(n);
            return out;
        }

        pub fn pack(items: anytype) Self {
            return switch (@typeInfo(@TypeOf(items))) {
                .@"struct" => |st| blk: {
                    comptime std.debug.assert(st.field_names.len <= cap);
                    var out: Self = .{};
                    inline for (st.field_names, 0..) |fname, i| out.pts[i] = @field(items, fname);
                    out.len = @intCast(st.field_names.len);
                    break :blk out;
                },
                .array => fromSlice(&items),
                .pointer => fromSlice(items),
                else => @compileError("expected tuple, array, or slice of Vec3"),
            };
        }

        pub inline fn slice(self: *const Self) []const Vec3 {
            return self.pts[0..self.len];
        }
    };
}

pub const WaypointBuf = PointBuf(6);
pub const CurveBuf = PointBuf(18);

pub fn wp(items: anytype) WaypointBuf {
    return WaypointBuf.pack(items);
}

pub fn crv(items: anytype) CurveBuf {
    return CurveBuf.pack(items);
}

pub const LimbFrame = struct {
    origin: Vec3,
    ux: Vec3,
    uy: Vec3,
    uz: Vec3,

    pub fn fromAxes(origin: Vec3, ux: Vec3, uy: Vec3, uz: Vec3) LimbFrame {
        return .{ .origin = origin, .ux = ux, .uy = uy, .uz = uz };
    }

    pub fn fromSegment(origin: Vec3, tip: Vec3, fwd_hint: Vec3, side: f32) LimbFrame {
        const uy = safeNorm(tip.sub(origin), Vec3.init(0, -1, 0));
        const uz = safeNorm(projectPerp(fwd_hint, uy), Vec3.init(0, 0, 1));
        const ux = safeNorm(uz.cross(uy).mul(side), Vec3.init(side, 0, 0));
        return .{ .origin = origin, .ux = ux, .uy = uy, .uz = uz };
    }

    pub fn fromDownAndLat(origin: Vec3, down_dir: Vec3, lat_hint: Vec3) LimbFrame {
        const uy = safeNorm(down_dir, Vec3.init(0, -1, 0));
        const ux = safeNorm(projectPerp(lat_hint, uy), Vec3.init(1, 0, 0));
        return .{ .origin = origin, .ux = ux, .uy = uy, .uz = safeNorm(ux.cross(uy), Vec3.init(0, 0, 1)) };
    }

    pub fn map(self: LimbFrame, dx: f32, dy: f32, dz: f32) Vec3 {
        return self.origin.add(self.ux.mul(dx)).add(self.uy.mul(dy)).add(self.uz.mul(dz));
    }

    pub fn at(self: LimbFrame, lp: Vec3) Vec3 {
        return self.map(lp.x, lp.y, lp.z);
    }

    pub fn dir(self: LimbFrame, dx: f32, dy: f32, dz: f32) Vec3 {
        return safeNorm(self.ux.mul(dx).add(self.uy.mul(dy)).add(self.uz.mul(dz)), self.uy);
    }

    pub fn mapAtlas(self: LimbFrame, atlas: *const LandmarkAtlas, bone: spec.Bone, lp: Vec3) Vec3 {
        return atlas.pt(bone, self.at(lp));
    }
};

pub fn computeVolRatio(o_bind: Vec3, i_bind: Vec3, o_posed: Vec3, i_posed: Vec3) f32 {
    const l0 = @max(vecLen(i_bind.sub(o_bind)), 0.025);
    const l1 = @max(vecLen(i_posed.sub(o_posed)), 0.025);
    return @sqrt(std.math.clamp(l0 / l1, 0.78, 1.36));
}

pub const MuscleBioProfile = struct {
    pcsa_gain: f32 = 1.0,
    tendon_mass_gain: f32 = 0.05,
    sex_gain: f32 = 0.16,
    concave_factor: f32 = 0.0,
    ptosis_gain: f32 = 0.0,
    anime_soften: f32 = 0.10,
};

pub const BioState = struct {
    k: f32,
    delta: f32,
    tendon_scale: f32,
    outward_scale: f32,
    inward_scale: f32,
    width_scale: f32,
    squareness: f32,
    concavity: f32,
    mtj_shrink: f32,
    ptosis_y: f32,
};

pub fn evalBioState(sp: CharSpec, prof: MuscleBioProfile, vol_ratio: f32) BioState {
    return evalBioStateRegion(sp, prof, vol_ratio, 1.0);
}

pub fn evalBioStateRegion(sp: CharSpec, prof: MuscleBioProfile, vol_ratio: f32, region_gain: f32) BioState {
    const mp = sp.muscle_params;
    const k = sp.height / 1.629;
    const bone_rob = (1.0 + 0.10 * sp.sex) * (1.0 - 0.08 * sp.stylize_anime) * std.math.clamp(sp.bone_params.robustness, 0.65, 1.50);
    const eff_mass = sp.muscle_mass * std.math.clamp(region_gain, 0.45, 1.75) * (1.0 + prof.sex_gain * sp.sex) * (1.0 - prof.anime_soften * sp.stylize_anime);
    const delta = (eff_mass - 1.0) * prof.pcsa_gain;
    const vr = std.math.clamp(vol_ratio, 0.80, 1.32);

    const mass_dev = std.math.clamp(sp.muscle_mass - 1.0, -0.55, 0.85);
    const tendon_scale = bone_rob * (1.0 + mass_dev * prof.tendon_mass_gain) * std.math.clamp(mp.tendon_scale, 0.65, 1.45);
    const bulge_m = std.math.clamp(mp.belly_bulge, 0.50, 1.65);
    const width_m = std.math.clamp(mp.belly_width, 0.65, 1.45);

    const outward_scale = (if (delta >= 0.0) (1.0 + 0.95 * delta) * vr else @max(0.26, 1.0 + 1.15 * delta) * vr) * bulge_m;
    const inward_scale = if (delta >= 0.0) 1.0 else @max(0.68, 1.0 + 0.30 * delta);
    const width_scale = (if (delta >= 0.0) (1.0 + 0.38 * delta) * (0.55 + 0.45 * vr) else @max(0.60, 1.0 + 0.42 * delta)) * width_m;

    const def_bias = (std.math.clamp(mp.definition, 0.0, 1.0) - 0.50) * 0.70;
    const base_sq = if (delta >= 0.0) 2.0 + 0.65 * clamp01(delta / 0.80) else 2.0 - 0.32 * clamp01(-delta / 0.55);
    const squareness = std.math.clamp(base_sq + def_bias, 1.50, 2.95);
    const concavity = if (delta < 0.0) prof.concave_factor * clamp01(-delta / 0.55) else 0.0;
    const mtj_shrink = (if (delta < 0.0) clamp01(-delta / 0.55) * 0.085 else -clamp01(delta / 0.75) * 0.032) + std.math.clamp(mp.tendon_bias, -0.14, 0.16);
    const ptosis_y = if (sp.skin_laxity > 0.25) -prof.ptosis_gain * (sp.skin_laxity - 0.25) * 0.018 * k else 0.0;

    return .{
        .k = k,
        .delta = delta,
        .tendon_scale = tendon_scale,
        .outward_scale = outward_scale,
        .inward_scale = inward_scale,
        .width_scale = width_scale,
        .squareness = squareness,
        .concavity = concavity,
        .mtj_shrink = mtj_shrink,
        .ptosis_y = ptosis_y,
    };
}

fn skewedBellyEnv(u: f32, peak_t: f32) f32 {
    if (u <= 0.0 or u >= 1.0) return 0.0;
    const pk = std.math.clamp(peak_t, 0.14, 0.86);
    const s = if (u < pk) 0.5 * (u / pk) else 0.5 + 0.5 * ((u - pk) / (1.0 - pk));
    return std.math.pow(f32, @max(@sin(s * std.math.pi), 0.0), 0.78);
}

inline fn signedPow(x: f32, e: f32) f32 {
    const ax = @abs(x);
    if (ax < 1e-6) return 0.0;
    const p = std.math.pow(f32, ax, e);
    return if (x < 0.0) -p else p;
}

pub fn evalPolylineCatmull(ctrl: []const Vec3, t_in: f32) Vec3 {
    const n = ctrl.len;
    if (n == 0) return .{};
    if (n == 1) return ctrl[0];
    const t = clamp01(t_in);
    if (n == 2) return lerpV(ctrl[0], ctrl[1], t);

    const scaled = t * @as(f32, @floatFromInt(n - 1));
    const idx1: usize = @min(@as(usize, @intFromFloat(@floor(scaled))), n - 2);
    const u = scaled - @as(f32, @floatFromInt(idx1));
    const p0 = ctrl[if (idx1 > 0) idx1 - 1 else 0];
    const p1 = ctrl[idx1];
    const p2 = ctrl[idx1 + 1];
    const p3 = ctrl[@min(idx1 + 2, n - 1)];
    const uu = u * u;
    const uuu = uu * u;

    const c0 = p1.mul(2.0);
    const c1 = p2.sub(p0).mul(u);
    const c2 = p0.mul(2.0).sub(p1.mul(5.0)).add(p2.mul(4.0)).sub(p3).mul(uu);
    const c3 = p3.sub(p0).add(p1.mul(3.0)).sub(p2.mul(3.0)).mul(uuu);
    return c0.add(c1).add(c2).add(c3).mul(0.5);
}

pub fn resampleCurve(in_pts: []const Vec3, out_pts: []Vec3) void {
    std.debug.assert(in_pts.len >= 2 and out_pts.len >= 2);
    const m = out_pts.len;
    const S: usize = 64;
    var dense: [S]Vec3 = undefined;
    var cum: [S]f32 = undefined;
    dense[0] = evalPolylineCatmull(in_pts, 0.0);
    cum[0] = 0.0;
    for (1..S) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(S - 1));
        dense[i] = evalPolylineCatmull(in_pts, t);
        cum[i] = cum[i - 1] + vecLen(dense[i].sub(dense[i - 1]));
    }
    const total = cum[S - 1];
    if (total < 1e-6) {
        for (out_pts) |*p| p.* = in_pts[0];
        return;
    }
    out_pts[0] = dense[0];
    out_pts[m - 1] = dense[S - 1];
    var cursor: usize = 0;
    for (1..m - 1) |i| {
        const target = total * (@as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(m - 1)));
        while (cursor + 2 < S and cum[cursor + 1] < target) : (cursor += 1) {}
        const seg = @max(cum[cursor + 1] - cum[cursor], 1e-7);
        out_pts[i] = lerpV(dense[cursor], dense[cursor + 1], clamp01((target - cum[cursor]) / seg));
    }
}

pub const PennationType = enum { fusiform, unipennate, bipennate, multipennate };

pub const AttachParts = struct {
    origin_part: u16,
    insert_part: u16,
    wrap_part: u16,
    part0: AnatPart,
    part1: ?AnatPart = null,
};

pub const SculptedSpec = struct {
    name: []const u8,
    origin: Vec3,
    insert: Vec3,
    waypoints: WaypointBuf = .{},
    outward_hint: Vec3,
    parts: ?AttachParts = null,
    origin_part: ?u16 = null,
    insert_part: ?u16 = null,
    wrap_part: ?u16 = null,
    part0: ?AnatPart = null,
    part1: ?AnatPart = null,
    clear_part1: bool = false,
    snap_origin: bool = true,
    snap_insert: bool = true,
    wrap_bone: bool = true,
    origin_outward_mm: ?f32 = null,
    insert_outward_mm: ?f32 = null,
    bone_clearance_mm: ?f32 = null,
    tendon_r0: f32,
    tendon_r1: f32,
    tendon_flat0: f32 = 0.65,
    tendon_flat1: f32 = 0.65,
    belly_w: f32,
    belly_h_out: f32,
    belly_h_in: f32,
    t_mtj0: f32 = 0.14,
    t_mtj1: f32 = 0.80,
    mtj_feather: f32 = 0.10,
    mtj_v_skew: f32 = 0.05,
    peak_t: f32 = 0.50,
    pennation: PennationType = .fusiform,
    lobe_grooves: u8 = 0,
    n_stations: usize = 20,
    n_radial: usize = 14,
    bio: ?MuscleBioProfile = null,
    vol_ratio: ?f32 = null,
    record_tendon: ?TendonKind = null,
    emit_proxy: bool = true,
    drape_surface: ?*const LayerSurface = null,
    no_drape: bool = false,
    drape_clearance_mm: ?f32 = null,
    flatten_left: f32 = 0.0,
    flatten_right: f32 = 0.0,
    twist_deg: f32 = 0.0,
    color_tone: ?f32 = null,
    epimysium: f32 = 0.0,
    shader_pennation: ?f32 = null,
};

pub const SheetSpec = struct {
    name: []const u8,
    origin_curve: CurveBuf,
    insert_curve: CurveBuf,
    mid_curve: ?CurveBuf = null,
    mid_bias: Vec3 = .{},
    outward_hint: Vec3,
    parts: ?AttachParts = null,
    origin_part: ?u16 = null,
    insert_part: ?u16 = null,
    wrap_part: ?u16 = null,
    part0: ?AnatPart = null,
    part1: ?AnatPart = null,
    clear_part1: bool = false,
    snap_origin: bool = true,
    snap_insert: bool = true,
    wrap_bone: bool = true,
    origin_outward_mm: ?f32 = null,
    insert_outward_mm: ?f32 = null,
    bone_clearance_mm: ?f32 = null,
    thickness_out: f32,
    thickness_in: f32,
    edge_thick: f32 = 0.0014,
    t_mtj0: f32 = 0.08,
    t_mtj1: f32 = 0.86,
    mtj_feather: f32 = 0.10,
    mtj0_center_boost: f32 = 0.0,
    mtj1_center_boost: f32 = 0.0,
    mtj0_u_curve: ?[]const f32 = null,
    mtj1_u_curve: ?[]const f32 = null,
    thick_u_curve: ?[]const f32 = null,
    twist_180_insert: bool = false,
    peak_v: f32 = 0.48,
    fascicle_grooves: u8 = 3,
    nu: usize = 12,
    nv: usize = 16,
    bio: ?MuscleBioProfile = null,
    vol_ratio: ?f32 = null,
    emit_proxy: bool = true,
    drape_surface: ?*const LayerSurface = null,
    no_drape: bool = false,
    drape_clearance_mm: ?f32 = null,
    pin_drape_v0: bool = true,
    pin_drape_v1: bool = true,
    color_tone: ?f32 = null,
    epimysium: f32 = 0.0,
    shader_pennation: f32 = 1.0,
};

pub const SegmentedSpec = struct {
    name: []const u8,
    origin_curve: CurveBuf,
    insert_curve: CurveBuf,
    mid_curve: ?CurveBuf = null,
    outward_hint: Vec3,
    parts: ?AttachParts = null,
    origin_part: ?u16 = null,
    insert_part: ?u16 = null,
    wrap_part: ?u16 = null,
    part0: ?AnatPart = null,
    part1: ?AnatPart = null,
    clear_part1: bool = false,
    snap_origin: bool = true,
    snap_insert: bool = true,
    wrap_bone: bool = true,
    bone_clearance_mm: ?f32 = null,
    thickness_out: f32,
    thickness_in: f32,
    edge_thick: f32 = 0.0015,
    band_vs: [3]f32 = .{ 0.21, 0.43, 0.65 },
    band_tilt: f32 = 0.035,
    band_half_w: f32 = 0.042,
    t_mtj0: f32 = 0.06,
    t_mtj1: f32 = 0.86,
    nu: usize = 8,
    nv: usize = 24,
    bio: ?MuscleBioProfile = null,
    emit_proxy: bool = true,
    color_tone: ?f32 = null,
    epimysium: f32 = 0.08,
};

pub const ApoSpec = struct {
    name: []const u8,
    origin_curve: CurveBuf,
    insert_curve: CurveBuf,
    mid_curve: ?CurveBuf = null,
    mid_bias: Vec3 = .{},
    outward_hint: Vec3,
    parts: ?AttachParts = null,
    origin_part: ?u16 = null,
    insert_part: ?u16 = null,
    wrap_part: ?u16 = null,
    part0: ?AnatPart = null,
    part1: ?AnatPart = null,
    clear_part1: bool = false,
    snap_origin: bool = true,
    snap_insert: bool = true,
    wrap_bone: bool = true,
    origin_outward_mm: ?f32 = null,
    insert_outward_mm: ?f32 = null,
    bone_clearance_mm: ?f32 = null,
    thickness: f32 = 0.0024,
    nu: usize = 8,
    nv: usize = 12,
    record_tendon: ?TendonKind = null,
    drape_surface: ?*const LayerSurface = null,
    no_drape: bool = false,
    drape_clearance_mm: ?f32 = null,
    pin_drape_v0: bool = true,
    pin_drape_v1: bool = true,
    drape_shrinkwrap: bool = false,
};

pub const RibbonSpec = struct {
    name: []const u8,
    p0: Vec3,
    pm: Vec3,
    p1: Vec3,
    lat_dir: Vec3,
    outward_hint: Vec3,
    w0: f32,
    wm: f32,
    w1: f32,
    thickness: f32,
    parts: ?AttachParts = null,
    part_mask: ?u16 = null,
    part0: ?AnatPart = null,
    part1: ?AnatPart = null,
    clear_part1: bool = false,
    snap_origin: bool = true,
    snap_insert: bool = true,
    origin_outward_mm: ?f32 = null,
    insert_outward_mm: ?f32 = null,
    bone_clearance_mm: ?f32 = null,
    nu: usize = 4,
    nv: usize = 12,
    record_tendon: ?TendonKind = null,
    drape_surface: ?*const LayerSurface = null,
    no_drape: bool = false,
    drape_clearance_mm: ?f32 = null,
    drape_shrinkwrap: ?bool = null,
};

pub const RetinaculumSpec = struct {
    name: []const u8,
    arc_curve: CurveBuf,
    axis_dir: Vec3,
    outward_hint: Vec3,
    parts: ?AttachParts = null,
    wrap_part: ?u16 = null,
    part0: ?AnatPart = null,
    part1: ?AnatPart = null,
    clear_part1: bool = false,
    band_width: f32 = 0.018,
    thickness: f32 = 0.0018,
    clearance_mm: f32 = 2.6,
    nu: usize = 12,
    nv: usize = 4,
};

pub const ScopeItem = union(enum) {
    sculpted: SculptedSpec,
    sheet: SheetSpec,
    segmented: SegmentedSpec,
    apo: ApoSpec,
    ribbon: RibbonSpec,
    retinaculum: RetinaculumSpec,
};

pub const LayerScope = struct {
    mb: *MuscleBuilder,
    parts: AttachParts,
    bio: MuscleBioProfile = .{},
    vol_ratio: f32 = 1.0,
    drape_surface: ?*const LayerSurface = null,
    drape_clearance_mm: ?f32 = null,
    origin_outward_mm: ?f32 = null,
    insert_outward_mm: ?f32 = null,
    bone_clearance_mm: ?f32 = null,

    pub fn withParts(self: LayerScope, p: AttachParts) LayerScope {
        var out = self;
        out.parts = p;
        return out;
    }

    pub fn withPart1(self: LayerScope, p1: ?AnatPart) LayerScope {
        var out = self;
        out.parts.part1 = p1;
        return out;
    }

    pub fn withBio(self: LayerScope, b: MuscleBioProfile) LayerScope {
        var out = self;
        out.bio = b;
        return out;
    }

    pub fn withVol(self: LayerScope, vr: f32) LayerScope {
        var out = self;
        out.vol_ratio = vr;
        return out;
    }

    pub fn withDrape(self: LayerScope, surf: ?*const LayerSurface, clearance_mm: ?f32) LayerScope {
        var out = self;
        out.drape_surface = surf;
        out.drape_clearance_mm = clearance_mm;
        return out;
    }

    pub fn withOutward(self: LayerScope, o_mm: f32, i_mm: f32) LayerScope {
        var out = self;
        out.origin_outward_mm = o_mm;
        out.insert_outward_mm = i_mm;
        return out;
    }

    pub fn withClearance(self: LayerScope, mm: ?f32) LayerScope {
        var out = self;
        out.bone_clearance_mm = mm;
        return out;
    }

    fn resolveParts(self: LayerScope, s: anytype) AttachParts {
        var p = s.parts orelse self.parts;
        if (@hasField(@TypeOf(s.*), "origin_part")) {
            if (s.origin_part) |v| p.origin_part = v;
            if (s.insert_part) |v| p.insert_part = v;
        }
        if (@hasField(@TypeOf(s.*), "wrap_part")) {
            if (s.wrap_part) |v| p.wrap_part = v;
        }
        if (@hasField(@TypeOf(s.*), "part_mask")) {
            if (s.part_mask) |v| p.wrap_part = v;
        }
        if (s.part0) |v| p.part0 = v;
        if (s.clear_part1) {
            p.part1 = null;
        } else if (s.part1) |v| {
            p.part1 = v;
        }
        return p;
    }

    fn resolveDrape(self: LayerScope, surf_opt: ?*const LayerSurface, no_drape: bool) ?*const LayerSurface {
        if (no_drape) return null;
        return surf_opt orelse self.drape_surface;
    }

    pub fn addSculpted(self: LayerScope, s: SculptedSpec) !void {
        try self.mb.addSculptedScoped(self, &s);
    }

    pub fn addSheet(self: LayerScope, s: SheetSpec) !void {
        try self.mb.addSheetScoped(self, &s);
    }

    pub fn addSegmented(self: LayerScope, s: SegmentedSpec) !void {
        try self.mb.addSegmentedScoped(self, &s);
    }

    pub fn addApo(self: LayerScope, s: ApoSpec) !void {
        try self.mb.addApoScoped(self, &s);
    }

    pub fn addRibbon(self: LayerScope, s: RibbonSpec) !void {
        try self.mb.addRibbonScoped(self, &s);
    }

    pub fn addRetinaculum(self: LayerScope, s: RetinaculumSpec) !void {
        try self.mb.addRetinaculumScoped(self, &s);
    }

    pub fn addItem(self: LayerScope, item: ScopeItem) !void {
        switch (item) {
            .sculpted => |*s| try self.mb.addSculptedScoped(self, s),
            .sheet => |*s| try self.mb.addSheetScoped(self, s),
            .segmented => |*s| try self.mb.addSegmentedScoped(self, s),
            .apo => |*s| try self.mb.addApoScoped(self, s),
            .ribbon => |*s| try self.mb.addRibbonScoped(self, s),
            .retinaculum => |*s| try self.mb.addRetinaculumScoped(self, s),
        }
    }

    pub fn addSculptedList(self: LayerScope, items: []const SculptedSpec) !void {
        for (items) |*s| try self.mb.addSculptedScoped(self, s);
    }

    pub fn addSheetList(self: LayerScope, items: []const SheetSpec) !void {
        for (items) |*s| try self.mb.addSheetScoped(self, s);
    }

    pub fn addApoList(self: LayerScope, items: []const ApoSpec) !void {
        for (items) |*s| try self.mb.addApoScoped(self, s);
    }

    pub fn addRibbonList(self: LayerScope, items: []const RibbonSpec) !void {
        for (items) |*s| try self.mb.addRibbonScoped(self, s);
    }

    pub fn addItems(self: LayerScope, items: []const ScopeItem) !void {
        for (items) |*it| try self.addItem(it.*);
    }
};

pub const MuscleBuilder = struct {
    mesh: *QuadMesh,
    scene: *AnatomyScene,
    atlas: *const LandmarkAtlas,
    anchors: *const OsteoAnchors,
    snapper: *const BoneCortexSnapper,
    audit: *AttachmentAudit,
    trace: ?*trace_mod.SculptTrace = null,
    region: MuscleRegion = .head_neck,
    muscle_count: usize = 0,

    pub fn regionGain(self: *const MuscleBuilder) f32 {
        const mp = self.atlas.sp.muscle_params;
        return switch (self.region) {
            .head_neck => mp.region_head_neck,
            .torso_front, .torso_back => mp.region_torso,
            .arm => mp.region_arm,
            .leg => mp.region_leg,
        };
    }

    pub fn captureLayerSurface(self: *const MuscleBuilder) !LayerSurface {
        if (self.snapper.host_api) |api| {
            return try LayerSurface.buildSingleHost(self.mesh.gpa, self.mesh, .muscle, api, self.snapper.host_ctx);
        }
        return try LayerSurface.buildSingle(self.mesh.gpa, self.mesh, .muscle);
    }

    pub fn drapePointOverSurface(
        surf: *const LayerSurface,
        part_mask: u16,
        p: Vec3,
        out_hint: Vec3,
        clearance_mm: f32,
        shrinkwrap: bool,
    ) Vec3 {
        const clr = clearance_mm * 0.001;
        const dir = safeNorm(out_hint, Vec3.init(0, 0, 1));
        var out_p = p;
        const hit = surf.queryOutermostSurfaceHit(part_mask, out_p, dir, 0.026, 0.044);
        if (hit.found) {
            const delta = hit.signed_t + clr;
            if (delta > 0.0) {
                out_p = out_p.add(dir.mul(@min(delta, 0.044)));
            } else if (shrinkwrap and delta < -0.0005) {
                out_p = out_p.add(dir.mul(@max(delta, -0.024)));
            }
        }
        const prox = surf.queryParts(part_mask, out_p, dir, 0.014);
        if (prox.soft.found and prox.soft.signed_dist < clr and prox.soft.normal.dot(dir) > 0.20) {
            const pn = safeNorm(prox.soft.normal.mul(0.65).add(dir.mul(0.35)), dir);
            const req = prox.soft.closest.add(pn.mul(clr)).sub(out_p).dot(pn);
            if (req > 0.0) out_p = out_p.add(pn.mul(@min(req, 0.014)));
        }
        return out_p;
    }

    pub fn drapeCurveOverSurface(
        surf: *const LayerSurface,
        part_mask: u16,
        pts: []Vec3,
        clearance_mm: f32,
        out_hint: Vec3,
        iters: usize,
    ) void {
        if (pts.len < 3) return;
        const n = pts.len;
        for (0..iters) |it| {
            for (1..n - 1) |i| {
                pts[i] = drapePointOverSurface(surf, part_mask, pts[i], out_hint, clearance_mm, false);
            }
            if (it + 1 < iters) {
                var prev = pts[0];
                for (1..n - 1) |i| {
                    const cur = pts[i];
                    const avg = prev.add(pts[i + 1]).mul(0.5);
                    pts[i] = cur.mul(0.68).add(avg.mul(0.32));
                    prev = cur;
                }
            }
        }
    }

    pub fn drapeGridOverSurface(
        surf: *const LayerSurface,
        part_mask: u16,
        grid: *[33][29]Vec3,
        nu: usize,
        nv: usize,
        clearance_mm: f32,
        out_hint: Vec3,
        pin_v0: bool,
        pin_v1: bool,
        shrinkwrap: bool,
        iters: usize,
    ) void {
        const v_start: usize = if (pin_v0) 1 else 0;
        const v_end: usize = if (pin_v1) nv else nv + 1;
        var tmp: [33][29]Vec3 = undefined;
        for (0..iters) |it| {
            for (0..nu + 1) |iu| {
                for (v_start..v_end) |iv| {
                    var ln = gridDiffNormal(grid, nu, nv, iu, iv, false);
                    if (ln.dot(out_hint) < 0.0) ln = ln.mul(-1.0);
                    const ray_dir = if (ln.dot(ln) > 1e-10) safeNorm(ln.norm().mul(0.35).add(out_hint.mul(0.65)), out_hint) else out_hint;
                    grid[iu][iv] = drapePointOverSurface(surf, part_mask, grid[iu][iv], ray_dir, clearance_mm, shrinkwrap);
                }
            }
            if (it + 1 < iters) {
                for (0..nu + 1) |iu| {
                    for (0..nv + 1) |iv| tmp[iu][iv] = grid[iu][iv];
                }
                for (0..nu + 1) |iu| {
                    for (v_start..v_end) |iv| {
                        var sum = Vec3{};
                        var cnt: f32 = 0.0;
                        if (iu > 0) {
                            sum = sum.add(tmp[iu - 1][iv]);
                            cnt += 1.0;
                        }
                        if (iu < nu) {
                            sum = sum.add(tmp[iu + 1][iv]);
                            cnt += 1.0;
                        }
                        if (iv > 0) {
                            sum = sum.add(tmp[iu][iv - 1]);
                            cnt += 1.0;
                        }
                        if (iv < nv) {
                            sum = sum.add(tmp[iu][iv + 1]);
                            cnt += 1.0;
                        }
                        if (cnt > 0.5) grid[iu][iv] = tmp[iu][iv].mul(0.62).add(sum.mul(0.38 / cnt));
                    }
                }
            }
        }
    }

    inline fn clearanceMm(self: *const MuscleBuilder, base_mm: f32) f32 {
        return base_mm * std.math.clamp(self.atlas.sp.muscle_params.bone_clearance_mm / 1.6, 0.12, 3.6);
    }

    fn recordTrace(
        self: *MuscleBuilder,
        name: []const u8,
        q_start: u32,
        raw_o: Vec3,
        snap_o: Vec3,
        raw_i: Vec3,
        snap_i: Vec3,
        spine_in: []const Vec3,
        origin_part: u16,
        insert_part: u16,
    ) !void {
        const tr = self.trace orelse return;
        const q_end: u32 = @intCast(self.mesh.quads.items.len);
        var mt: trace_mod.MuscleTrace = .{
            .name = name,
            .region = self.region,
            .quad_start = q_start,
            .quad_count = q_end - q_start,
            .raw_origin = raw_o,
            .snapped_origin = snap_o,
            .raw_insert = raw_i,
            .snapped_insert = snap_i,
            .snap_shift_mm = 0.5 * (vecLen(snap_o.sub(raw_o)) + vecLen(snap_i.sub(raw_i))) * 1000.0,
            .bone_gap_mm = 0.5 * (self.snapper.measureGapMm(snap_o, origin_part) + self.snapper.measureGapMm(snap_i, insert_part)),
        };
        const n_out = @min(trace_mod.MAX_SPINE_SAMPLES, spine_in.len);
        mt.spine_n = @intCast(n_out);
        if (n_out >= 2) {
            for (0..n_out) |si| mt.spine[si] = spine_in[(si * (spine_in.len - 1)) / (n_out - 1)];
        }
        try tr.muscles.append(tr.gpa, mt);
    }

    pub fn stampNewVerts(self: *MuscleBuilder, start_v: usize, p0: AnatPart, p1_opt: ?AnatPart) void {
        const id0: u8 = @backingInt(p0);
        const p1 = p1_opt orelse p0;
        const id1: u8 = @backingInt(p1);
        if (id0 == id1) {
            for (self.mesh.verts.items[start_v..]) |*v| {
                v.bones[0] = id0;
                v.bones[1] = id0;
            }
            return;
        }
        const sp = self.atlas.sp;
        const is_torso_arm = (p0 == .torso and (p1 == .arm_l or p1 == .arm_r)) or (p1 == .torso and (p0 == .arm_l or p0 == .arm_r));
        const is_torso_leg = (p0 == .torso and (p1 == .leg_l or p1 == .leg_r)) or (p1 == .torso and (p0 == .leg_l or p0 == .leg_r));
        const is_hn_torso = (p0 == .head_neck and p1 == .torso) or (p0 == .torso and p1 == .head_neck);

        for (self.mesh.verts.items[start_v..]) |*v| {
            const p = v.pos;
            if (is_torso_arm) {
                const arm_id = if (p0 == .torso) id1 else id0;
                const torso_id: u8 = @backingInt(AnatPart.torso);
                const above_axilla = (p.y > sp.y_axilla + 0.012);
                const in_arm = if (above_axilla) (@abs(p.x) > sp.chest_rx * 0.88) else (@abs(p.x) > sp.chest_rx * 1.08);
                const in_torso = (@abs(p.x) < sp.shoulder_x * 1.05);
                if (in_arm and in_torso) {
                    v.bones[0] = torso_id;
                    v.bones[1] = arm_id;
                } else if (in_arm) {
                    v.bones[0] = arm_id;
                    v.bones[1] = arm_id;
                } else {
                    v.bones[0] = torso_id;
                    v.bones[1] = torso_id;
                }
            } else if (is_torso_leg) {
                const leg_id = if (p0 == .torso) id1 else id0;
                const torso_id: u8 = @backingInt(AnatPart.torso);
                if (p.y > sp.y_iliac + 0.020) {
                    v.bones[0] = torso_id;
                    v.bones[1] = torso_id;
                } else if (p.y < sp.y_crotch - 0.025) {
                    v.bones[0] = leg_id;
                    v.bones[1] = leg_id;
                } else {
                    v.bones[0] = torso_id;
                    v.bones[1] = leg_id;
                }
            } else if (is_hn_torso) {
                const hn_id: u8 = @backingInt(AnatPart.head_neck);
                const torso_id: u8 = @backingInt(AnatPart.torso);
                if (p.y > sp.y_chin - 0.005) {
                    v.bones[0] = hn_id;
                    v.bones[1] = hn_id;
                } else if (p.y < sp.y_clavicle - 0.045) {
                    v.bones[0] = torso_id;
                    v.bones[1] = torso_id;
                } else {
                    v.bones[0] = hn_id;
                    v.bones[1] = torso_id;
                }
            } else {
                v.bones[0] = id0;
                v.bones[1] = id1;
            }
        }
    }

    pub fn scope(self: *MuscleBuilder, parts: AttachParts) LayerScope {
        return .{ .mb = self, .parts = parts };
    }

    fn defaultScope(self: *MuscleBuilder) LayerScope {
        return self.scope(.{ .origin_part = 0, .insert_part = 0, .wrap_part = 0, .part0 = .torso });
    }

    pub fn addSculptedMuscle(self: *MuscleBuilder, d: SculptedSpec) !void {
        try self.addSculptedScoped(self.defaultScope(), &d);
    }

    pub fn addMuscleSheet(self: *MuscleBuilder, d: SheetSpec) !void {
        try self.addSheetScoped(self.defaultScope(), &d);
    }

    pub fn addSegmentedMuscle(self: *MuscleBuilder, d: SegmentedSpec) !void {
        try self.addSegmentedScoped(self.defaultScope(), &d);
    }

    pub fn addAponeurosisSheet(self: *MuscleBuilder, d: ApoSpec) !void {
        try self.addApoScoped(self.defaultScope(), &d);
    }

    pub fn addTendonRibbon(self: *MuscleBuilder, d: RibbonSpec) !void {
        try self.addRibbonScoped(self.defaultScope(), &d);
    }

    pub fn addRetinaculum(self: *MuscleBuilder, d: RetinaculumSpec) !void {
        try self.addRetinaculumScoped(self.defaultScope(), &d);
    }

    fn addSculptedScoped(self: *MuscleBuilder, sc: LayerScope, d: *const SculptedSpec) !void {
        const sp = self.atlas.sp;
        const mp = sp.muscle_params;
        const p = sc.resolveParts(d);
        const bio = evalBioStateRegion(sp, d.bio orelse sc.bio, d.vol_ratio orelse sc.vol_ratio, self.regionGain());
        const k = bio.k;
        const out_hint = safeNorm(d.outward_hint, Vec3.init(0, 0, 1));
        const q_start: u32 = @intCast(self.mesh.quads.items.len);
        const do_snap = mp.snap_to_bone;

        const o_mm = d.origin_outward_mm orelse sc.origin_outward_mm orelse 0.25;
        const i_mm = d.insert_outward_mm orelse sc.insert_outward_mm orelse 0.25;
        const b_clr = d.bone_clearance_mm orelse sc.bone_clearance_mm orelse 1.6;
        const drape = sc.resolveDrape(d.drape_surface, d.no_drape);
        const d_clr = d.drape_clearance_mm orelse sc.drape_clearance_mm orelse 1.4;

        const p_orig = if (d.snap_origin and do_snap) self.snapper.snapToCortex(d.origin, p.origin_part, o_mm, out_hint) else d.origin;
        const p_ins = if (d.snap_insert and do_snap) self.snapper.snapToCortex(d.insert, p.insert_part, i_mm, out_hint) else d.insert;

        if (d.snap_origin) self.audit.recordPoint(self.snapper, d.name, p_orig, p.origin_part);
        if (d.snap_insert) self.audit.recordPoint(self.snapper, d.name, p_ins, p.insert_part);

        var ctrl: [8]Vec3 = undefined;
        var n_ctrl: usize = 0;
        ctrl[n_ctrl] = p_orig;
        n_ctrl += 1;
        for (d.waypoints.slice()) |w| {
            ctrl[n_ctrl] = w;
            n_ctrl += 1;
        }
        ctrl[n_ctrl] = p_ins;
        n_ctrl += 1;

        const n_st = std.math.clamp(d.n_stations, 10, 36);
        const n_rad_raw = std.math.clamp(d.n_radial, 8, 20);
        const nr = n_rad_raw - (n_rad_raw % 2);

        var spine: [36]Vec3 = undefined;
        resampleCurve(ctrl[0..n_ctrl], spine[0..n_st]);

        if (@abs(bio.ptosis_y) > 1e-5) {
            for (1..n_st - 1) |i| {
                const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n_st - 1));
                spine[i].y += bio.ptosis_y * @sin(t * std.math.pi);
            }
        }
        if (d.wrap_bone and do_snap) self.snapper.wrapCurveOverBone(spine[0..n_st], p.wrap_part, self.clearanceMm(b_clr), out_hint, 3);
        if (drape) |dsurf| drapeCurveOverSurface(dsurf, p.wrap_part, spine[0..n_st], d_clr, out_hint, 3);

        const t_mtj0 = std.math.clamp(d.t_mtj0 + bio.mtj_shrink, 0.03, 0.42);
        const t_mtj1 = std.math.clamp(d.t_mtj1 - bio.mtj_shrink, t_mtj0 + 0.16, 0.96);
        const belly_span = @max(t_mtj1 - t_mtj0, 0.15);

        const tr0 = d.tendon_r0 * k * bio.tendon_scale;
        const tr1 = d.tendon_r1 * k * bio.tendon_scale;
        if (d.record_tendon) |tk| self.audit.recordTendonWidth(tk, 2.0 * @max(tr0, tr1) * 1000.0);

        const bw = d.belly_w * k * bio.width_scale;
        const bh_out = d.belly_h_out * k * bio.outward_scale;
        const bh_in = d.belly_h_in * k * bio.inward_scale;
        const exp_p = 2.0 / bio.squareness;
        const tone = d.color_tone orelse defaultMuscleTone(d.name);
        const pen_sh = d.shader_pennation orelse pennationShaderVal(d.pennation);
        const twist_rad = d.twist_deg * std.math.pi / 180.0;
        const flat_l = std.math.clamp(d.flatten_left, 0.0, 0.58);
        const flat_r = std.math.clamp(d.flatten_right, 0.0, 0.58);

        const v_start = self.mesh.verts.items.len;
        var rings: [36][21]u32 = undefined;
        var prev_v = Vec3{};

        for (0..n_st) |i| {
            const tan = spineTangent(spine[0..n_st], i, Vec3.init(0, -1, 0));
            const fr = stepSpineFrame(tan, out_hint, if (i > 0) prev_v else null);
            prev_v = fr.v;
            var u_ax = fr.u;
            var v_ax = fr.v;

            const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n_st - 1));
            if (@abs(twist_rad) > 1e-4) {
                const ang = twist_rad * smoothstep(0.08, 0.94, t);
                const ca = @cos(ang);
                const sa = @sin(ang);
                const nu_ax = u_ax.mul(ca).add(v_ax.mul(sa));
                v_ax = v_ax.mul(ca).sub(u_ax.mul(sa));
                u_ax = nu_ax;
            }
            const bt = clamp01((t - t_mtj0) / belly_span);
            const env = skewedBellyEnv(bt, d.peak_t);
            const end_taper = 0.72 + 0.28 * smoothstep(0.0, 0.08, t) * smoothstep(1.0, 0.92, t);

            const t_rad_u = lerp(tr0, tr1, t) * end_taper;
            const t_rad_v = t_rad_u * lerp(d.tendon_flat0, d.tendon_flat1, t);

            const cur_w = lerp(t_rad_u, @max(bw, t_rad_u), env);
            const cur_h_out = lerp(t_rad_v, @max(bh_out, t_rad_v), env);
            const cur_h_in = lerp(t_rad_v * 0.85, @max(bh_in, t_rad_v * 0.85), env);
            const center = spine[i].add(v_ax.mul((cur_h_out - cur_h_in) * 0.22 * env));
            const feather = @max(d.mtj_feather, 0.04);

            for (0..nr + 1) |ri| {
                const u_ring = @as(f32, @floatFromInt(ri)) / @as(f32, @floatFromInt(nr));
                const theta = if (ri == nr) -0.5 * std.math.pi else (u_ring - 0.25) * std.math.tau;
                const ct = @cos(theta);
                const st = @sin(theta);
                const sx = signedPow(ct, exp_p);
                const sy_raw = signedPow(st, exp_p);

                var local_u = sx * cur_w;
                var local_v = if (st >= 0.0) sy_raw * cur_h_out else sy_raw * cur_h_in;

                var contact_ao: f32 = 1.0;
                if (flat_l > 1e-4 and ct > 0.15) {
                    const fw = smoothstep(0.15, 0.92, ct) * env;
                    local_u *= (1.0 - flat_l * fw);
                    contact_ao -= 0.22 * flat_l * fw;
                }
                if (flat_r > 1e-4 and ct < -0.15) {
                    const fw = smoothstep(0.15, 0.92, -ct) * env;
                    local_u *= (1.0 - flat_r * fw);
                    contact_ao -= 0.22 * flat_r * fw;
                }
                if (st > 0.15 and bio.concavity > 0.01 and env > 0.1) {
                    local_v -= cur_h_out * bio.concavity * 0.38 * ((1.0 - ct * ct) * st * env);
                }

                var groove_ao: f32 = contact_ao;
                const f_rel = std.math.clamp(mp.fascicle_relief, 0.0, 2.0);
                if (st > 0.0 and env > 0.08 and f_rel > 1e-4) {
                    switch (d.pennation) {
                        .fusiform => {},
                        .unipennate => local_v += cur_h_out * (0.08 * f_rel * @sin(theta * 2.0 + t * 2.4) * st * env),
                        .bipennate => {
                            const center_dip = @exp(-ct * ct * 14.0) * st * env;
                            local_v -= cur_h_out * 0.12 * f_rel * center_dip;
                            groove_ao -= 0.16 * f_rel * center_dip;
                        },
                        .multipennate => {
                            const wave = @abs(@sin(ct * std.math.pi * 2.0));
                            local_v += cur_h_out * 0.07 * f_rel * (wave - 0.5) * st * env;
                            groove_ao -= 0.12 * f_rel * (1.0 - wave) * st * env;
                        },
                    }
                    if (d.lobe_grooves > 0) {
                        const gf = @as(f32, @floatFromInt(d.lobe_grooves));
                        const g = @abs(@sin(ct * std.math.pi * gf));
                        local_v -= cur_h_out * 0.075 * f_rel * (1.0 - g) * st * env;
                        groove_ao -= 0.14 * f_rel * (1.0 - g) * st * env;
                    }
                }

                const ao_def = 0.72 + 0.56 * std.math.clamp(mp.definition, 0.0, 1.0);
                const flank_ao = 1.0 - (0.38 * ao_def) * (ct * ct) - 0.22 * @max(-st, 0.0);
                groove_ao = std.math.clamp(groove_ao * flank_ao, 0.34, 1.0);
                const mtj = evalMtj(t, d.mtj_v_skew * (0.5 - 0.5 * st), t_mtj0, t_mtj1, feather);
                if (@abs(local_u) < 1e-6) local_u = 0.0;

                rings[i][ri] = try self.mesh.addVert(.{
                    .pos = center.add(u_ax.mul(local_u)).add(v_ax.mul(local_v)),
                    .uv = .{ u_ring, t },
                    .outline_w = 0.0009,
                    .spec = groove_ao,
                    .extra = mtj,
                    .weights = .{ tone, pen_sh, d.epimysium, 0.0 },
                });
            }
        }

        for (0..n_st - 1) |i| try self.mesh.bridgeOpen(rings[i][0 .. nr + 1], rings[i + 1][0 .. nr + 1], .muscle);

        const tan0 = safeNorm(spine[1].sub(spine[0]), Vec3.init(0, -1, 0));
        const tan1 = safeNorm(spine[n_st - 1].sub(spine[n_st - 2]), Vec3.init(0, -1, 0));
        const c0 = try self.mesh.addVert(.{
            .pos = spine[0].sub(tan0.mul(@min(tr0 * 0.35, 0.0025))),
            .uv = .{ 0.5, 0.0 },
            .outline_w = 0.0007,
            .spec = 0.72,
            .extra = if (t_mtj0 > 0.03) 1.0 else 0.0,
            .weights = .{ tone, pen_sh, d.epimysium, 0.0 },
        });
        const c1 = try self.mesh.addVert(.{
            .pos = spine[n_st - 1].add(tan1.mul(@min(tr1 * 0.35, 0.0025))),
            .uv = .{ 0.5, 1.0 },
            .outline_w = 0.0007,
            .spec = 0.72,
            .extra = if (t_mtj1 < 0.97) 1.0 else 0.0,
            .weights = .{ tone, pen_sh, d.epimysium, 0.0 },
        });
        var rk: usize = 0;
        while (rk + 1 < nr) : (rk += 2) {
            _ = try self.mesh.addQuad(.{ .v = .{ c0, rings[0][rk + 2], rings[0][rk + 1], rings[0][rk] }, .region = .muscle });
            _ = try self.mesh.addQuad(.{ .v = .{ c1, rings[n_st - 1][rk], rings[n_st - 1][rk + 1], rings[n_st - 1][rk + 2] }, .region = .muscle });
        }

        self.stampNewVerts(v_start, p.part0, p.part1);
        self.muscle_count += 1;
        try self.recordTrace(d.name, q_start, d.origin, p_orig, d.insert, p_ins, spine[0..n_st], p.origin_part, p.insert_part);
    }

    const SheetGrid = struct {
        orig_s: [33]Vec3,
        ins_s: [33]Vec3,
        grid: [33][29]Vec3,
        nrms: [33][29]Vec3,
        raw_o_mid: Vec3,
        raw_i_mid: Vec3,
        flip_winding: bool,
    };

    const SheetPrepOpts = struct {
        name: []const u8,
        origin_curve: []const Vec3,
        insert_curve: []const Vec3,
        mid_curve: ?[]const Vec3,
        mid_bias: Vec3 = .{},
        out_hint: Vec3,
        origin_part: u16,
        insert_part: u16,
        wrap_part: u16,
        snap_origin: bool,
        snap_insert: bool,
        wrap_bone: bool,
        origin_outward_mm: f32,
        insert_outward_mm: f32,
        bone_clearance_mm: f32,
        audit_mid: bool,
        ptosis_y: f32 = 0.0,
        twist_180_insert: bool = false,
        k: f32 = 1.0,
        record_tendon: ?TendonKind = null,
        drape_surface: ?*const LayerSurface = null,
        drape_clearance_mm: f32 = 1.5,
        pin_drape_v0: bool = true,
        pin_drape_v1: bool = true,
        drape_shrinkwrap: bool = false,
        backface_dot_min: ?f32 = -0.25,
    };

    fn computeGridNormals(
        grid: *const [33][29]Vec3,
        nu: usize,
        nv: usize,
        flip: bool,
        out_hint: Vec3,
        backface_dot_min: ?f32,
    ) [33][29]Vec3 {
        var nrms: [33][29]Vec3 = undefined;
        for (0..nu + 1) |iu| {
            for (0..nv + 1) |iv| {
                var n = gridDiffNormal(grid, nu, nv, iu, iv, flip);
                if (n.dot(n) < 1e-10) {
                    n = out_hint;
                } else {
                    n = n.norm();
                    if (backface_dot_min) |min_dot| {
                        if (n.dot(out_hint) < min_dot) n = safeNorm(n.mul(-0.3).add(out_hint), out_hint);
                    }
                }
                nrms[iu][iv] = n;
            }
        }
        return nrms;
    }

    fn prepSheetGrid(self: *MuscleBuilder, nu: usize, nv: usize, o: SheetPrepOpts) SheetGrid {
        const do_snap = self.atlas.sp.muscle_params.snap_to_bone;
        var out: SheetGrid = undefined;
        var mid_s: [33]Vec3 = undefined;
        resampleCurve(o.origin_curve, out.orig_s[0 .. nu + 1]);
        resampleCurve(o.insert_curve, out.ins_s[0 .. nu + 1]);
        out.raw_o_mid = out.orig_s[nu / 2];
        out.raw_i_mid = out.ins_s[nu / 2];
        const has_mid = o.mid_curve != null;
        if (o.mid_curve) |mc| resampleCurve(mc, mid_s[0 .. nu + 1]);

        for (0..nu + 1) |iu| {
            const on_edge = iu == 0 or (o.audit_mid and iu == nu / 2) or iu == nu;
            if (o.snap_origin) {
                if (do_snap) out.orig_s[iu] = self.snapper.snapToCortex(out.orig_s[iu], o.origin_part, o.origin_outward_mm, o.out_hint);
                if (on_edge) self.audit.recordPoint(self.snapper, o.name, out.orig_s[iu], o.origin_part);
            }
            if (o.snap_insert) {
                if (do_snap) out.ins_s[iu] = self.snapper.snapToCortex(out.ins_s[iu], o.insert_part, o.insert_outward_mm, o.out_hint);
                if (on_edge) self.audit.recordPoint(self.snapper, o.name, out.ins_s[iu], o.insert_part);
            }
        }

        if (o.record_tendon) |tk| {
            const w_mid = 0.5 * (vecLen(out.orig_s[nu].sub(out.orig_s[0])) + vecLen(out.ins_s[nu].sub(out.ins_s[0]))) * 1000.0;
            self.audit.recordTendonWidth(tk, w_mid);
        }

        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const p0 = out.orig_s[iu];
            const p1 = if (o.twist_180_insert) blk: {
                const fold_u = smoothstep(0.55, 1.0, uf);
                break :blk lerpV(out.ins_s[iu], out.ins_s[0], fold_u * 0.72).sub(o.out_hint.mul(fold_u * 0.0085 * o.k));
            } else out.ins_s[iu];
            const pm = if (has_mid) mid_s[iu].add(o.mid_bias) else lerpV(p0, p1, 0.5).add(o.mid_bias);

            var fiber: [29]Vec3 = undefined;
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                var p = evalQuadBezier(p0, pm, p1, vf);
                if (@abs(o.ptosis_y) > 1e-5) p.y += o.ptosis_y * @sin(vf * std.math.pi) * (0.4 + 0.6 * uf);
                if (o.twist_180_insert and vf > 0.35 and vf < 0.96) {
                    const tw_env = @sin(clamp01((vf - 0.35) / 0.61) * std.math.pi);
                    const roll_lip = @exp(-std.math.pow(f32, (uf - 0.72) / 0.18, 2.0)) * 0.0055 * o.k * tw_env;
                    const deep_tuck = smoothstep(0.76, 1.0, uf) * 0.0095 * o.k * tw_env;
                    p = p.add(o.out_hint.mul(roll_lip - deep_tuck));
                }
                fiber[iv] = p;
            }
            if (o.wrap_bone and do_snap) self.snapper.wrapCurveOverBone(fiber[0 .. nv + 1], o.wrap_part, self.clearanceMm(o.bone_clearance_mm), o.out_hint, 3);
            for (0..nv + 1) |iv| out.grid[iu][iv] = fiber[iv];
        }
        if (o.drape_surface) |dsurf| {
            drapeGridOverSurface(dsurf, o.wrap_part, &out.grid, nu, nv, o.drape_clearance_mm, o.out_hint, o.pin_drape_v0, o.pin_drape_v1, o.drape_shrinkwrap, 4);
            if (o.wrap_bone and do_snap) {
                for (0..nu + 1) |iu| {
                    var fiber: [29]Vec3 = undefined;
                    for (0..nv + 1) |iv| fiber[iv] = out.grid[iu][iv];
                    self.snapper.wrapCurveOverBone(fiber[0 .. nv + 1], o.wrap_part, self.clearanceMm(o.bone_clearance_mm), o.out_hint, 2);
                    for (0..nv + 1) |iv| out.grid[iu][iv] = fiber[iv];
                }
            }
        }

        out.flip_winding = gridDiffNormal(&out.grid, nu, nv, nu / 2, nv / 2, false).dot(o.out_hint) < 0.0;
        out.nrms = computeGridNormals(&out.grid, nu, nv, out.flip_winding, o.out_hint, o.backface_dot_min);
        return out;
    }

    fn emitSheetVertPair(
        self: *MuscleBuilder,
        p_mid: Vec3,
        n: Vec3,
        h_out: f32,
        h_in: f32,
        uv: [2]f32,
        ow_top: f32,
        ow_bot: f32,
        spec_top: f32,
        spec_bot: f32,
        mtj: f32,
        weights: [4]f32,
    ) !struct { top: u32, bot: u32 } {
        const top = try self.mesh.addVert(.{ .pos = p_mid.add(n.mul(h_out)), .uv = uv, .outline_w = ow_top, .spec = spec_top, .extra = mtj, .weights = weights });
        const bot = try self.mesh.addVert(.{ .pos = p_mid.sub(n.mul(h_in)), .uv = uv, .outline_w = ow_bot, .spec = spec_bot, .extra = mtj, .weights = weights });
        return .{ .top = top, .bot = bot };
    }

    fn finishSheet(
        self: *MuscleBuilder,
        nu: usize,
        nv: usize,
        top_id: *const [33][29]u32,
        bot_id: *const [33][29]u32,
        flip: bool,
        reg: Region,
        v_start: usize,
        p0: AnatPart,
        p1: ?AnatPart,
    ) !void {
        try self.emitClosedSheetQuads(nu, nv, top_id, bot_id, flip, reg);
        self.stampNewVerts(v_start, p0, p1);
    }

    fn recordGridTrace(self: *MuscleBuilder, name: []const u8, q_start: u32, sg: *const SheetGrid, nu: usize, nv: usize, origin_part: u16, insert_part: u16) !void {
        const cu = nu / 2;
        var mid_sp: [29]Vec3 = undefined;
        for (0..nv + 1) |iv| mid_sp[iv] = sg.grid[cu][iv];
        try self.recordTrace(name, q_start, sg.raw_o_mid, sg.orig_s[cu], sg.raw_i_mid, sg.ins_s[cu], mid_sp[0 .. nv + 1], origin_part, insert_part);
    }

    fn addSheetScoped(self: *MuscleBuilder, sc: LayerScope, d: *const SheetSpec) !void {
        const sp = self.atlas.sp;
        const mp = sp.muscle_params;
        const p = sc.resolveParts(d);
        const bio = evalBioStateRegion(sp, d.bio orelse sc.bio, d.vol_ratio orelse sc.vol_ratio, self.regionGain());
        const k = bio.k;
        const out_hint = safeNorm(d.outward_hint, Vec3.init(0, 0, 1));
        const q_start: u32 = @intCast(self.mesh.quads.items.len);

        const nu = std.math.clamp(d.nu, 4, 32);
        const nv = std.math.clamp(d.nv, 6, 28);
        const sg = self.prepSheetGrid(nu, nv, .{
            .name = d.name,
            .origin_curve = d.origin_curve.slice(),
            .insert_curve = d.insert_curve.slice(),
            .mid_curve = if (d.mid_curve) |*mc| mc.slice() else null,
            .mid_bias = d.mid_bias,
            .out_hint = out_hint,
            .origin_part = p.origin_part,
            .insert_part = p.insert_part,
            .wrap_part = p.wrap_part,
            .snap_origin = d.snap_origin,
            .snap_insert = d.snap_insert,
            .wrap_bone = d.wrap_bone,
            .origin_outward_mm = d.origin_outward_mm orelse sc.origin_outward_mm orelse 0.25,
            .insert_outward_mm = d.insert_outward_mm orelse sc.insert_outward_mm orelse 0.25,
            .bone_clearance_mm = d.bone_clearance_mm orelse sc.bone_clearance_mm orelse 1.5,
            .audit_mid = true,
            .ptosis_y = bio.ptosis_y,
            .twist_180_insert = d.twist_180_insert,
            .k = k,
            .drape_surface = sc.resolveDrape(d.drape_surface, d.no_drape),
            .drape_clearance_mm = d.drape_clearance_mm orelse sc.drape_clearance_mm orelse 1.5,
            .pin_drape_v0 = d.pin_drape_v0,
            .pin_drape_v1 = d.pin_drape_v1,
            .backface_dot_min = if (d.twist_180_insert) null else -0.35,
        });

        const t_out_base = d.thickness_out * k * bio.outward_scale;
        const t_in_base = d.thickness_in * k * bio.inward_scale;
        const t_edge = @max(d.edge_thick * k * bio.tendon_scale, 0.0008);
        const feather = @max(d.mtj_feather, 0.04);
        const tone = d.color_tone orelse defaultMuscleTone(d.name);

        const v_start = self.mesh.verts.items.len;
        var top_id: [33][29]u32 = undefined;
        var bot_id: [33][29]u32 = undefined;

        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const u_exp = lerp(0.55, 0.36, clamp01((bio.squareness - 1.65) / 1.0));
            const u_env = std.math.pow(f32, @max(@sin(uf * std.math.pi), 0.0), u_exp);
            const thick_u = if (d.thick_u_curve) |tc| std.math.clamp(evalProfileCurve(tc, uf), 0.12, 1.8) else 1.0;

            const u_center_bell = @exp(-std.math.pow(f32, (uf - 0.5) / 0.24, 2.0));
            const base_m0 = if (d.mtj0_u_curve) |mc0| evalProfileCurve(mc0, uf) else (d.t_mtj0 + d.mtj0_center_boost * u_center_bell);
            const base_m1 = if (d.mtj1_u_curve) |mc1| evalProfileCurve(mc1, uf) else (d.t_mtj1 - d.mtj1_center_boost * u_center_bell);
            const t_mtj0 = std.math.clamp(base_m0 + bio.mtj_shrink, 0.02, 0.72);
            const t_mtj1 = std.math.clamp(base_m1 - bio.mtj_shrink, @min(t_mtj0 + 0.08, 0.96), 0.98);
            const bspan = @max(t_mtj1 - t_mtj0, 0.12);

            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                const bt = clamp01((vf - t_mtj0) / bspan);
                const full_env = u_env * skewedBellyEnv(bt, d.peak_v) * thick_u;
                const mtj = evalMtj(vf, 0.0, t_mtj0, t_mtj1, feather);

                var h_out = lerp(t_edge * 0.65, t_out_base, full_env * (1.0 - 0.72 * mtj));
                const h_in = lerp(t_edge * 0.35, t_in_base, full_env * (1.0 - 0.65 * mtj));

                if (d.twist_180_insert and uf > 0.65 and vf > 0.35 and vf < 0.88) {
                    h_out += t_out_base * 0.22 * (smoothstep(0.65, 0.92, uf) * @sin(clamp01((vf - 0.35) / 0.53) * std.math.pi));
                }
                if (bio.concavity > 0.01 and full_env > 0.15) {
                    h_out = @max(t_edge * 0.45, h_out - t_out_base * bio.concavity * 0.48 * (@sin(uf * std.math.pi) * @sin(bt * std.math.pi)));
                }

                var groove_ao: f32 = 1.0;
                const f_rel = std.math.clamp(mp.fascicle_relief, 0.0, 2.0);
                if (d.fascicle_grooves > 0 and full_env > 0.10 and mtj < 0.75 and f_rel > 1e-4) {
                    const gf = @as(f32, @floatFromInt(d.fascicle_grooves));
                    const g_str = (1.0 - @abs(@sin(uf * std.math.pi * gf))) * full_env * (1.0 - mtj) * f_rel;
                    h_out = @max(t_edge * 0.45, h_out - t_out_base * 0.11 * g_str);
                    groove_ao -= 0.14 * g_str;
                }

                const edge_prox = 1.0 - smoothstep(0.0, 0.18, @min(uf, 1.0 - uf)) * smoothstep(0.0, 0.12, @min(vf, 1.0 - vf));
                const pair = try self.emitSheetVertPair(sg.grid[iu][iv], sg.nrms[iu][iv], h_out, h_in, .{ uf, vf }, 0.0009, 0.0007, std.math.clamp(groove_ao * (1.0 - 0.34 * edge_prox), 0.44, 1.0), 0.54, mtj, .{ tone, d.shader_pennation, d.epimysium, 0.0 });
                top_id[iu][iv] = pair.top;
                bot_id[iu][iv] = pair.bot;
            }
        }

        try self.finishSheet(nu, nv, &top_id, &bot_id, sg.flip_winding, .muscle, v_start, p.part0, p.part1);
        self.muscle_count += 1;
        try self.recordGridTrace(d.name, q_start, &sg, nu, nv, p.origin_part, p.insert_part);
    }

    fn addSegmentedScoped(self: *MuscleBuilder, sc: LayerScope, d: *const SegmentedSpec) !void {
        const sp = self.atlas.sp;
        const p = sc.resolveParts(d);
        const bio = evalBioStateRegion(sp, d.bio orelse sc.bio, 1.0, self.regionGain());
        const k = bio.k;
        const out_hint = safeNorm(d.outward_hint, Vec3.init(0, 0, 1));
        const q_start: u32 = @intCast(self.mesh.quads.items.len);

        const nu = std.math.clamp(d.nu, 4, 24);
        const nv = std.math.clamp(d.nv, 14, 28);
        const sg = self.prepSheetGrid(nu, nv, .{
            .name = d.name,
            .origin_curve = d.origin_curve.slice(),
            .insert_curve = d.insert_curve.slice(),
            .mid_curve = if (d.mid_curve) |*mc| mc.slice() else null,
            .out_hint = out_hint,
            .origin_part = p.origin_part,
            .insert_part = p.insert_part,
            .wrap_part = p.wrap_part,
            .snap_origin = d.snap_origin,
            .snap_insert = d.snap_insert,
            .wrap_bone = d.wrap_bone,
            .origin_outward_mm = 0.25,
            .insert_outward_mm = 0.25,
            .bone_clearance_mm = d.bone_clearance_mm orelse sc.bone_clearance_mm orelse 1.8,
            .audit_mid = false,
            .backface_dot_min = -0.25,
        });

        const t_out_base = d.thickness_out * k * bio.outward_scale;
        const t_in_base = d.thickness_in * k * bio.inward_scale;
        const t_edge = @max(d.edge_thick * k * bio.tendon_scale, 0.0010);
        const ab_relief = clamp01(0.45 + 0.75 * (bio.delta + 0.25));
        const tone = d.color_tone orelse 0.48;

        const v_start = self.mesh.verts.items.len;
        var top_id: [33][29]u32 = undefined;
        var bot_id: [33][29]u32 = undefined;

        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const u_env = std.math.pow(f32, @max(@sin(uf * std.math.pi), 0.0), 0.42);
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));

                var band_hit: f32 = 0.0;
                for (d.band_vs, 0..) |bv, bi| {
                    const v_center = bv + (uf - 0.5) * d.band_tilt * (0.85 + 0.15 * @as(f32, @floatFromInt(bi)));
                    const dist = @abs(vf - v_center) / @max(d.band_half_w, 0.015);
                    if (dist < 1.5) band_hit = @max(band_hit, @exp(-dist * dist * 1.85));
                }

                const v_env = smoothstep(0.0, 0.10, vf) * smoothstep(1.0, 0.84, vf) * (1.0 - 0.18 * smoothstep(0.68, 0.92, vf));
                var h_out = lerp(t_edge * 0.6, t_out_base, u_env * v_env * (1.0 - 0.58 * band_hit * ab_relief));
                const h_in = lerp(t_edge * 0.4, t_in_base, u_env * v_env);
                if (bio.concavity > 0.01) h_out = @max(t_edge * 0.5, h_out * (1.0 - 0.30 * bio.concavity));

                const m0 = 1.0 - smoothstep(d.t_mtj0 - 0.03, d.t_mtj0 + 0.05, vf);
                const m1 = smoothstep(d.t_mtj1 - 0.06, d.t_mtj1 + 0.05, vf);
                const mtj = clamp01(@max(@max(m0, m1), band_hit * 0.86));
                const edge_prox = 1.0 - smoothstep(0.0, 0.22, @min(uf, 1.0 - uf));
                const ao_top = std.math.clamp((1.0 - 0.32 * edge_prox) * (1.0 - 0.26 * band_hit * ab_relief), 0.44, 1.0);

                const pair = try self.emitSheetVertPair(sg.grid[iu][iv], sg.nrms[iu][iv], h_out, h_in, .{ uf, vf }, 0.0009, 0.0007, ao_top, 0.54, mtj, .{ tone, 0.0, d.epimysium, 0.0 });
                top_id[iu][iv] = pair.top;
                bot_id[iu][iv] = pair.bot;
            }
        }

        try self.finishSheet(nu, nv, &top_id, &bot_id, sg.flip_winding, .muscle, v_start, p.part0, p.part1);
        self.muscle_count += 1;
        try self.recordGridTrace(d.name, q_start, &sg, nu, nv, p.origin_part, p.insert_part);
    }

    fn addApoScoped(self: *MuscleBuilder, sc: LayerScope, d: *const ApoSpec) !void {
        const sp = self.atlas.sp;
        const p = sc.resolveParts(d);
        const bio = evalBioState(sp, .{ .pcsa_gain = 0.04, .tendon_mass_gain = 0.04, .sex_gain = 0.08, .anime_soften = 0.06 }, 1.0);
        const out_hint = safeNorm(d.outward_hint, Vec3.init(0, 0, 1));

        const nu = std.math.clamp(d.nu, 3, 28);
        const nv = std.math.clamp(d.nv, 4, 28);
        const sg = self.prepSheetGrid(nu, nv, .{
            .name = d.name,
            .origin_curve = d.origin_curve.slice(),
            .insert_curve = d.insert_curve.slice(),
            .mid_curve = if (d.mid_curve) |*mc| mc.slice() else null,
            .mid_bias = d.mid_bias,
            .out_hint = out_hint,
            .origin_part = p.origin_part,
            .insert_part = p.insert_part,
            .wrap_part = p.wrap_part,
            .snap_origin = d.snap_origin,
            .snap_insert = d.snap_insert,
            .wrap_bone = d.wrap_bone,
            .origin_outward_mm = d.origin_outward_mm orelse sc.origin_outward_mm orelse 0.25,
            .insert_outward_mm = d.insert_outward_mm orelse sc.insert_outward_mm orelse 0.25,
            .bone_clearance_mm = d.bone_clearance_mm orelse sc.bone_clearance_mm orelse 1.4,
            .audit_mid = false,
            .record_tendon = d.record_tendon,
            .drape_surface = sc.resolveDrape(d.drape_surface, d.no_drape),
            .drape_clearance_mm = d.drape_clearance_mm orelse sc.drape_clearance_mm orelse 1.0,
            .pin_drape_v0 = d.pin_drape_v0,
            .pin_drape_v1 = d.pin_drape_v1,
            .drape_shrinkwrap = d.drape_shrinkwrap,
            .backface_dot_min = -0.25,
        });

        const half_t = @max(d.thickness * 0.5 * bio.k * bio.tendon_scale, 0.0006);
        const v_start = self.mesh.verts.items.len;
        var top_id: [33][29]u32 = undefined;
        var bot_id: [33][29]u32 = undefined;

        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const s = @sin(uf * std.math.pi);
            const ht = half_t * (0.55 + 0.45 * s);
            const ao = 0.78 + 0.22 * s;
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                const pair = try self.emitSheetVertPair(sg.grid[iu][iv], sg.nrms[iu][iv], ht, ht * 0.65, .{ uf, vf }, 0.0007, 0.0006, ao, 0.62, 1.0, .{ 0.5, 0.0, 0.0, 0.0 });
                top_id[iu][iv] = pair.top;
                bot_id[iu][iv] = pair.bot;
            }
        }

        try self.finishSheet(nu, nv, &top_id, &bot_id, sg.flip_winding, .tendon, v_start, p.part0, p.part1);
    }

    fn addRibbonScoped(self: *MuscleBuilder, sc: LayerScope, d: *const RibbonSpec) !void {
        const p = sc.resolveParts(d);
        const ld = safeNorm(d.lat_dir, Vec3.init(0, 0, 1));
        const drape = sc.resolveDrape(d.drape_surface, d.no_drape);
        try self.addApoScoped(sc, &.{
            .name = d.name,
            .origin_curve = crv(.{ d.p0.sub(ld.mul(d.w0)), d.p0, d.p0.add(ld.mul(d.w0)) }),
            .insert_curve = crv(.{ d.p1.sub(ld.mul(d.w1)), d.p1, d.p1.add(ld.mul(d.w1)) }),
            .mid_curve = crv(.{ d.pm.sub(ld.mul(d.wm)), d.pm, d.pm.add(ld.mul(d.wm)) }),
            .outward_hint = d.outward_hint,
            .parts = .{ .origin_part = p.wrap_part, .insert_part = p.wrap_part, .wrap_part = p.wrap_part, .part0 = p.part0, .part1 = p.part1 },
            .snap_origin = d.snap_origin,
            .snap_insert = d.snap_insert,
            .origin_outward_mm = d.origin_outward_mm orelse sc.origin_outward_mm orelse 0.20,
            .insert_outward_mm = d.insert_outward_mm orelse sc.insert_outward_mm orelse 0.20,
            .wrap_bone = true,
            .bone_clearance_mm = d.bone_clearance_mm orelse sc.bone_clearance_mm orelse 1.4,
            .thickness = d.thickness,
            .nu = d.nu,
            .nv = d.nv,
            .record_tendon = d.record_tendon,
            .drape_surface = drape,
            .no_drape = drape == null,
            .drape_clearance_mm = d.drape_clearance_mm orelse sc.drape_clearance_mm orelse 1.0,
            .pin_drape_v0 = d.snap_origin,
            .pin_drape_v1 = d.snap_insert,
            .drape_shrinkwrap = d.drape_shrinkwrap orelse (drape != null),
        });
    }

    fn addRetinaculumScoped(self: *MuscleBuilder, sc: LayerScope, d: *const RetinaculumSpec) !void {
        const p = sc.resolveParts(d);
        const bio = evalBioState(self.atlas.sp, .{ .pcsa_gain = 0.03, .tendon_mass_gain = 0.03, .sex_gain = 0.08, .anime_soften = 0.08 }, 1.0);
        const k = bio.k;
        const ax = safeNorm(d.axis_dir, Vec3.init(0, 1, 0));
        const out_hint = safeNorm(d.outward_hint, Vec3.init(0, 0, 1));
        const half_w = d.band_width * 0.5 * k * bio.tendon_scale;

        const nu = std.math.clamp(d.nu, 6, 18);
        const nv = std.math.clamp(d.nv, 2, 6);
        var center: [33]Vec3 = undefined;
        resampleCurve(d.arc_curve.slice(), center[0 .. nu + 1]);

        center[0] = self.snapper.snapToCortex(center[0], p.wrap_part, 0.25, null);
        center[nu] = self.snapper.snapToCortex(center[nu], p.wrap_part, 0.25, null);
        self.snapper.wrapCurveOverBone(center[0 .. nu + 1], p.wrap_part, d.clearance_mm, out_hint, 4);

        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const arch_w = smoothstep(0.0, 0.26, @min(uf, 1.0 - uf));
            if (arch_w < 0.999) center[iu] = lerpV(self.snapper.snapToCortex(center[iu], p.wrap_part, 0.30, null), center[iu], arch_w);
        }
        {
            var prev = center[0];
            for (1..nu) |iu| {
                const cur = center[iu];
                center[iu] = cur.mul(0.72).add(prev.add(center[iu + 1]).mul(0.14));
                prev = cur;
            }
        }

        var n_station: [33]Vec3 = undefined;
        for (0..nu + 1) |iu| {
            const bhit = self.snapper.bvh.queryBoneNearest(p.wrap_part, center[iu], null, 0.045);
            var n_raw = if (bhit.found) safeNorm(bhit.normal.mul(0.65).add(out_hint.mul(0.35)), out_hint) else out_hint;
            if (n_raw.dot(out_hint) < -0.20) n_raw = out_hint;
            n_station[iu] = n_raw;
        }
        for (0..2) |_| {
            var prev_n = n_station[0];
            for (1..nu) |iu| {
                const cur_n = n_station[iu];
                n_station[iu] = safeNorm(cur_n.mul(0.60).add(prev_n.add(n_station[iu + 1]).mul(0.20)), cur_n);
                prev_n = cur_n;
            }
        }

        var grid: [33][29]Vec3 = undefined;
        var nrms: [33][29]Vec3 = undefined;
        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const tang = safeNorm(center[@min(iu + 1, nu)].sub(center[if (iu > 0) iu - 1 else 0]), Vec3.init(1, 0, 0));
            var n_u = safeNorm(n_station[iu].sub(tang.mul(n_station[iu].dot(tang))), out_hint);
            var binorm = ax.sub(tang.mul(ax.dot(tang)));
            if (binorm.dot(binorm) < 1e-6) binorm = tang.cross(n_u);
            binorm = safeNorm(binorm, Vec3.init(0, 1, 0));
            n_u = safeNorm(tang.cross(binorm), n_u);
            if (n_u.dot(n_station[iu]) < 0.0) n_u = n_u.mul(-1.0);

            const hw = half_w * (0.72 + 0.28 * @sin(uf * std.math.pi));
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                grid[iu][iv] = self.snapper.pushOutsideBone(center[iu].add(binorm.mul((vf - 0.5) * 2.0 * hw)), p.wrap_part, 0.25, n_u);
                nrms[iu][iv] = n_u;
            }
        }

        const flip_winding = gridDiffNormal(&grid, nu, nv, nu / 2, nv / 2, false).dot(nrms[nu / 2][nv / 2]) < 0.0;
        const ht = @max(d.thickness * 0.5 * k * bio.tendon_scale, 0.0005);
        const v_start = self.mesh.verts.items.len;
        var top_id: [33][29]u32 = undefined;
        var bot_id: [33][29]u32 = undefined;

        for (0..nu + 1) |iu| {
            const uf = @as(f32, @floatFromInt(iu)) / @as(f32, @floatFromInt(nu));
            const end_taper = 0.28 + 0.72 * @sin(uf * std.math.pi);
            for (0..nv + 1) |iv| {
                const vf = @as(f32, @floatFromInt(iv)) / @as(f32, @floatFromInt(nv));
                const bevel = (0.58 + 0.42 * @sin(vf * std.math.pi)) * end_taper;
                const pair = try self.emitSheetVertPair(grid[iu][iv], nrms[iu][iv], ht * bevel, ht * 0.55 * bevel, .{ vf, uf }, 0.0006, 0.0005, 0.85, 0.62, 1.0, .{ 0.5, 0.0, 0.0, 0.0 });
                top_id[iu][iv] = pair.top;
                bot_id[iu][iv] = pair.bot;
            }
        }

        try self.finishSheet(nu, nv, &top_id, &bot_id, flip_winding, .tendon, v_start, p.part0, p.part1);
    }

    fn emitClosedSheetQuads(
        self: *MuscleBuilder,
        nu: usize,
        nv: usize,
        top_id: *const [33][29]u32,
        bot_id: *const [33][29]u32,
        flip: bool,
        reg: Region,
    ) !void {
        const pushQ = struct {
            fn run(m: *QuadMesh, q: [4]u32, rev: bool, r: Region) !void {
                _ = try m.addQuad(.{ .v = if (rev) .{ q[0], q[3], q[2], q[1] } else q, .region = r });
            }
        }.run;

        for (0..nu) |iu| {
            for (0..nv) |iv| {
                try pushQ(self.mesh, .{ top_id[iu][iv], top_id[iu + 1][iv], top_id[iu + 1][iv + 1], top_id[iu][iv + 1] }, flip, reg);
                try pushQ(self.mesh, .{ bot_id[iu][iv], bot_id[iu][iv + 1], bot_id[iu + 1][iv + 1], bot_id[iu + 1][iv] }, flip, reg);
            }
        }
        for (0..nu) |iu| {
            try pushQ(self.mesh, .{ top_id[iu + 1][0], top_id[iu][0], bot_id[iu][0], bot_id[iu + 1][0] }, flip, reg);
            try pushQ(self.mesh, .{ top_id[iu][nv], top_id[iu + 1][nv], bot_id[iu + 1][nv], bot_id[iu][nv] }, flip, reg);
        }
        for (0..nv) |iv| {
            try pushQ(self.mesh, .{ top_id[0][iv], top_id[0][iv + 1], bot_id[0][iv + 1], bot_id[0][iv] }, flip, reg);
            try pushQ(self.mesh, .{ top_id[nu][iv + 1], top_id[nu][iv], bot_id[nu][iv], bot_id[nu][iv + 1] }, flip, reg);
        }
    }
};

test "muscle shared primitives compile and preserve invariants" {
    std.testing.refAllDecls(@This());
    std.testing.refAllDecls(MuscleBuilder);
    std.testing.refAllDecls(LayerScope);
    std.testing.refAllDecls(LimbFrame);

    const p0 = Vec3{};
    const p1 = Vec3.init(0, -1, 0);
    const mid_on = Vec3.init(0.1, -0.5, 0.2);
    const ctrl = bezierMidCtrl(p0, mid_on, p1);
    const eval = evalQuadBezier(p0, ctrl, p1, 0.5);
    try std.testing.expectApproxEqAbs(mid_on.x, eval.x, 1e-5);
    try std.testing.expectApproxEqAbs(mid_on.z, eval.z, 1e-5);

    const fr = LimbFrame.fromSegment(p0, p1, Vec3.init(0, 0, 1), 1.0);
    const pt_w = fr.map(0.05, 0.2, 0.03);
    try std.testing.expect(@abs(fr.at(.{ .x = 0.05, .y = 0.2, .z = 0.03 }).x - pt_w.x) < 1e-6);

    const s_fr = stepSpineFrame(Vec3.init(0, -1, 0), Vec3.init(0, 0, 1), null);
    try std.testing.expectApproxEqAbs(@as(f32, 0.0), s_fr.u.dot(s_fr.v), 1e-5);

    const wps = wp(.{ p0, mid_on, p1 });
    try std.testing.expectEqual(@as(usize, 3), wps.slice().len);
    const cs = crv(.{ p0, p1 });
    try std.testing.expectEqual(@as(usize, 2), cs.slice().len);
}
