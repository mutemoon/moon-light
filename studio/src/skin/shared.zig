const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../core/spec.zig");
const qm = @import("../core/quadmesh.zig");

pub const Vec3 = math.Vec3;
pub const Region = spec.Region;
pub const Bone = spec.Bone;
pub const QuadMesh = qm.QuadMesh;
pub const Vertex = qm.Vertex;

pub inline fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0.0, 1.0);
}

pub inline fn smoothstep(e0: f32, e1: f32, x: f32) f32 {
    const d = e1 - e0;
    if (@abs(d) < 1e-6) return if (x >= e1) 1.0 else 0.0;
    const t = clamp01((x - e0) / d);
    return t * t * (3.0 - 2.0 * t);
}

pub inline fn gauss(x: f32, s: f32) f32 {
    const u = x / s;
    return @exp(-0.5 * u * u);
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

pub fn rotateAroundAxis(v: Vec3, axis_in: Vec3, angle: f32) Vec3 {
    if (@abs(angle) < 1e-5) return v;
    const axis = safeNorm(axis_in, Vec3.init(0, 1, 0));
    const c = @cos(angle);
    const s = @sin(angle);
    return v.mul(c).add(axis.cross(v).mul(s)).add(axis.mul(axis.dot(v) * (1.0 - c)));
}

pub fn bezier3(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, t_in: f32) Vec3 {
    const t = clamp01(t_in);
    const u = 1.0 - t;
    return p0.mul(u * u * u).add(p1.mul(3.0 * u * u * t)).add(p2.mul(3.0 * u * t * t)).add(p3.mul(t * t * t));
}

pub fn bezier3Tan(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, t_in: f32) Vec3 {
    const t = clamp01(t_in);
    const u = 1.0 - t;
    return p1.sub(p0).mul(3.0 * u * u).add(p2.sub(p1).mul(6.0 * u * t)).add(p3.sub(p2).mul(3.0 * t * t));
}

pub const Curve5 = struct {
    pts: [5]Vec3,
    is_two_span: bool = false,

    pub fn cubic(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3) Curve5 {
        return .{ .pts = .{ p0, p1, p2, p3, p3 }, .is_two_span = false };
    }

    pub fn twoSpan(p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, p4: Vec3) Curve5 {
        return .{ .pts = .{ p0, p1, p2, p3, p4 }, .is_two_span = true };
    }

    fn span(self: Curve5, t_in: f32) struct { p0: Vec3, p1: Vec3, p2: Vec3, p3: Vec3, u: f32 } {
        const t = clamp01(t_in);
        if (!self.is_two_span) return .{ .p0 = self.pts[0], .p1 = self.pts[1], .p2 = self.pts[2], .p3 = self.pts[3], .u = t };
        const m = self.pts[3].sub(self.pts[1]).mul(0.32);
        return if (t <= 0.5)
            .{ .p0 = self.pts[0], .p1 = self.pts[1], .p2 = self.pts[2].sub(m), .p3 = self.pts[2], .u = t * 2.0 }
        else
            .{ .p0 = self.pts[2], .p1 = self.pts[2].add(m), .p2 = self.pts[3], .p3 = self.pts[4], .u = (t - 0.5) * 2.0 };
    }

    pub fn eval(self: Curve5, t_in: f32) Vec3 {
        const s = self.span(t_in);
        return bezier3(s.p0, s.p1, s.p2, s.p3, s.u);
    }

    pub fn tangent(self: Curve5, t_in: f32) Vec3 {
        const s = self.span(t_in);
        return safeNorm(bezier3Tan(s.p0, s.p1, s.p2, s.p3, s.u), Vec3.init(0, -1, 0));
    }
};

pub const HandFrame = struct {
    origin: Vec3,
    ax_rad: Vec3,
    ax_dors: Vec3,
    ax_dist: Vec3,
    ax_u_ortho: Vec3,

    pub fn fromWrist(p_wr: Vec3, dir_f: Vec3, side: f32) HandFrame {
        const fwd = Vec3.init(0, 0, 1);
        const h_dist = dir_f.add(Vec3.init(side * 0.14, -0.05, 0.08)).norm();
        const h_dors = fwd.cross(h_dist).mul(side).norm();
        const h_rad = h_dist.cross(h_dors).mul(side).norm();
        const h_u_ortho = h_dors.cross(h_dist).norm();
        return .{ .origin = p_wr, .ax_rad = h_rad, .ax_dors = h_dors, .ax_dist = h_dist, .ax_u_ortho = h_u_ortho };
    }

    pub inline fn pt(self: HandFrame, cr: f32, cd: f32, cl: f32) Vec3 {
        return self.origin.add(self.ax_rad.mul(cr)).add(self.ax_dors.mul(cd)).add(self.ax_dist.mul(cl));
    }

    pub inline fn rotPalmar(fwd_d: Vec3, dors_d: Vec3, ang: f32) Vec3 {
        return fwd_d.mul(@cos(ang)).add(dors_d.mul(-@sin(ang))).norm();
    }
};

pub fn limbArmRingFrame(dir: Vec3, side: f32) struct { u: Vec3, v: Vec3 } {
    const fwd = Vec3.init(0, 0, 1);
    const v_raw = dir.cross(if (side > 0.0) fwd.mul(-1.0) else fwd).norm();
    const v_up = if (v_raw.y < 0.0) v_raw.mul(-1.0) else v_raw;
    return .{ .u = v_up.cross(dir).norm(), .v = v_up };
}

pub fn addBone1Vert(mesh: *QuadMesh, pos: Vec3, uv: [2]f32, outline_w: f32, spec_v: f32, extra_v: f32, bone: Bone) !u32 {
    var v: Vertex = .{ .pos = pos, .uv = uv, .outline_w = outline_w, .spec = spec_v, .extra = extra_v };
    qm.setBone1(&v, bone);
    return mesh.addVert(v);
}

pub fn addBone2Vert(mesh: *QuadMesh, pos: Vec3, uv: [2]f32, outline_w: f32, spec_v: f32, extra_v: f32, b0: Bone, w0: f32, b1: Bone) !u32 {
    var v: Vertex = .{ .pos = pos, .uv = uv, .outline_w = outline_w, .spec = spec_v, .extra = extra_v };
    qm.setBone2(&v, b0, w0, b1, 1.0 - w0);
    return mesh.addVert(v);
}

pub fn capOctRing(mesh: *QuadMesh, ring: [8]u32, region: Region) !void {
    _ = try mesh.addQuad(.{ .v = .{ ring[0], ring[1], ring[2], ring[7] }, .region = region });
    _ = try mesh.addQuad(.{ .v = .{ ring[7], ring[2], ring[3], ring[6] }, .region = region });
    _ = try mesh.addQuad(.{ .v = .{ ring[6], ring[3], ring[4], ring[5] }, .region = region });
}

pub fn coonsCellPos(mesh: *const QuadMesh, grid: anytype, r: usize, c: usize, max_r: usize, max_c: usize) Vec3 {
    const u = @as(f32, @floatFromInt(c)) / @as(f32, @floatFromInt(max_c));
    const vr = @as(f32, @floatFromInt(r)) / @as(f32, @floatFromInt(max_r));
    const ou = 1.0 - u;
    const ov = 1.0 - vr;
    const v = mesh.verts.items;
    const edge = v[grid[0][c]].pos.mul(ov).add(v[grid[max_r][c]].pos.mul(vr)).add(v[grid[r][0]].pos.mul(ou)).add(v[grid[r][max_c]].pos.mul(u));
    const corner = v[grid[0][0]].pos.mul(ou * ov).add(v[grid[0][max_c]].pos.mul(u * ov)).add(v[grid[max_r][0]].pos.mul(ou * vr)).add(v[grid[max_r][max_c]].pos.mul(u * vr));
    return edge.sub(corner);
}

pub fn fillGridBorder(comptime R: usize, comptime C: usize, grid: *[R][C]u32, ring: *const [2 * (R - 1) + 2 * (C - 1)]u32) void {
    const mr = R - 1;
    const mc = C - 1;
    for (0..mc + 1) |i| grid[0][i] = ring[i];
    for (1..mr + 1) |i| grid[i][mc] = ring[mc + i];
    for (1..mc + 1) |i| grid[mr][mc - i] = ring[mc + mr + i];
    for (1..mr) |i| grid[mr - i][0] = ring[2 * mc + mr + i];
}

pub fn emitSplitQuadFan(mesh: *QuadMesh, c0: u32, c1: u32, f0: u32, f1: u32, f2: u32, f3: u32, m1: u32, m2: u32, rev_winding: bool, region: Region) !void {
    const quads: [4][4]u32 = if (!rev_winding)
        .{ .{ c0, c1, m2, m1 }, .{ c0, m1, f1, f0 }, .{ m1, m2, f2, f1 }, .{ m2, c1, f3, f2 } }
    else
        .{ .{ m1, m2, c1, c0 }, .{ f0, f1, m1, c0 }, .{ f1, f2, m2, m1 }, .{ f2, f3, c1, m2 } };
    for (quads) |qv| _ = try mesh.addQuad(.{ .v = qv, .region = region });
}

pub fn prefixSum(counts: []const u32, offsets: []u32) u32 {
    var sum: u32 = 0;
    for (counts, 0..) |cnt, i| {
        offsets[i] = sum;
        sum += cnt;
    }
    return sum;
}

pub fn bridgeOpenSided(mesh: *QuadMesh, lo: []const u32, hi: []const u32, flip_reverse: bool, region: Region) !void {
    if (!flip_reverse) {
        try mesh.bridgeOpen(lo, hi, region);
        return;
    }
    std.debug.assert(lo.len == hi.len and lo.len >= 2);
    var i = lo.len - 1;
    while (i > 0) : (i -= 1) _ = try mesh.addQuad(.{ .v = .{ lo[i], lo[i - 1], hi[i - 1], hi[i] }, .region = region });
}

pub fn emitGridQuads(mesh: *QuadMesh, grid: anytype, nu: usize, nv: usize, region: Region) !void {
    for (0..nu) |iu| for (0..nv) |iv| {
        _ = try mesh.addQuad(.{ .v = .{ grid[iu][iv], grid[iu][iv + 1], grid[iu + 1][iv + 1], grid[iu + 1][iv] }, .region = region });
    };
}

pub fn addTorusRing(mesh: *QuadMesh, center: Vec3, axis: Vec3, major_r: f32, minor_r: f32, reg_primary: Region, reg_accent: Region, accent_mod: usize) !void {
    const ax = safeNorm(axis, Vec3.init(0, 1, 0));
    const ref_up = if (@abs(ax.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(0, 0, 1);
    const u_ax = safeNorm(ax.cross(ref_up), Vec3.init(1, 0, 0));
    const v_ax = safeNorm(ax.cross(u_ax), Vec3.init(0, 0, 1));
    const NU: usize = 16;
    const NV: usize = 8;
    var grid: [NU][NV]u32 = undefined;
    for (0..NU) |i| {
        const a = @as(f32, @floatFromInt(i)) * (std.math.tau / @as(f32, NU));
        const rad = u_ax.mul(@cos(a)).add(v_ax.mul(@sin(a)));
        const ring_c = center.add(rad.mul(major_r));
        for (0..NV) |j| {
            const b = @as(f32, @floatFromInt(j)) * (std.math.tau / @as(f32, NV));
            grid[i][j] = try addBone1Vert(mesh, ring_c.add(rad.mul(@cos(b) * minor_r).add(ax.mul(@sin(b) * minor_r))), .{ @as(f32, @floatFromInt(i)) / @as(f32, NU), @as(f32, @floatFromInt(j)) / @as(f32, NV) }, 0.0011, 0.92, 0.0, .head);
        }
    }
    for (0..NU) |i| {
        const ni = (i + 1) % NU;
        const reg: Region = if (accent_mod > 0 and (i % accent_mod == 0)) reg_accent else reg_primary;
        for (0..NV) |j| _ = try mesh.addQuad(.{ .v = .{ grid[i][j], grid[ni][j], grid[ni][(j + 1) % NV], grid[i][(j + 1) % NV] }, .region = reg });
    }
}

pub const ProfileKind = enum { blade6, wisp4, ribbon4 };

pub const LockSpec = struct {
    curve: Curve5,
    w: f32,
    t: f32,
    segs: usize = 10,
    prof: ProfileKind = .blade6,
    camber: f32 = 0.42,
    ridge: f32 = 0.30,
    edge: f32 = 0.64,
    rw: f32 = 0.55,
    pt: f32 = 0.34,
    tp: f32 = 0.72,
    tip_min: f32 = 0.00085,
    tw0: f32 = 0.0,
    tw1: f32 = 0.0,
    hint: ?Vec3 = null,
    rp: f32 = 0.42,
    clr: f32 = 0.008,
    rt: f32 = 0.0,
    v0: f32 = 0.08,
    v1: f32 = 0.96,
    uo: f32 = 0.0,
    sw: f32 = 0.95,
    os: f32 = 1.0,
    reg: Region = .hair,
};

pub fn widthEnvelope(t: f32, root_w: f32, peak_t: f32, tip_power: f32) f32 {
    const p = std.math.clamp(peak_t, 0.08, 0.72);
    if (t <= p) {
        const s = smoothstep(0.0, p, t);
        return lerp(root_w, 1.0, s);
    }
    const u = clamp01((t - p) / (1.0 - p));
    return @sin(std.math.pow(f32, 1.0 - u, tip_power) * std.math.pi * 0.5);
}

fn stepLockOut(cur_out: Vec3, tan: Vec3, pt: Vec3, out_hint: ?Vec3, radial_pull: f32) Vec3 {
    var out_v = projectPerp(cur_out, tan);
    if (radial_pull > 0.0) {
        const target_hint = out_hint orelse safeNorm(pt, out_v);
        const h_proj = projectPerp(target_hint, tan);
        if (h_proj.dot(h_proj) > 1e-4) {
            const hn = safeNorm(h_proj, out_v);
            if (hn.dot(out_v) > -0.25) {
                out_v = safeNorm(out_v.mul(1.0 - radial_pull).add(hn.mul(radial_pull)), out_v);
            }
        }
    }
    return safeNorm(out_v, Vec3.init(0, 0, 1));
}

fn addLockStationFrame(pts: []const Vec3, tans: []const Vec3, st: LockSpec, i: usize, n: usize, cur_out: *Vec3) struct { out: Vec3, side: Vec3, t: f32 } {
    const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n));
    const tan = tans[i];
    if (i > 0) cur_out.* = stepLockOut(cur_out.*, tan, pts[i], st.hint, st.rp);
    const out = rotateAroundAxis(cur_out.*, tan, lerp(st.tw0, st.tw1, smoothstep(0.0, 1.0, t)));
    return .{ .out = out, .side = safeNorm(tan.cross(out), Vec3.init(1, 0, 0)), .t = t };
}

pub fn addHairLock(mesh: *QuadMesh, hf: anytype, st: LockSpec) !void {
    const n = st.segs;
    std.debug.assert(n >= 2 and n < 20);
    var pts: [21]Vec3 = undefined;
    var tans: [21]Vec3 = undefined;
    for (0..n + 1) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n));
        var p = st.curve.eval(t);
        if (st.clr > 0.0) {
            const clr = if (st.rt > 0.0) @max(0.002, st.clr - st.rt * (1.0 - smoothstep(0.0, 0.24, t))) else st.clr;
            p = hf.pushOutsideHead(p, clr);
        }
        pts[i] = p;
    }
    for (0..n + 1) |i| {
        const raw = if (i == 0) pts[1].sub(pts[0]) else if (i == n) pts[n].sub(pts[n - 1]) else pts[i + 1].sub(pts[i - 1]);
        tans[i] = safeNorm(raw, st.curve.tangent(@as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n))));
    }

    var cur_out: Vec3 = blk: {
        var proj = projectPerp(st.hint orelse safeNorm(pts[0], Vec3.init(0, 1, 0)), tans[0]);
        if (proj.dot(proj) < 1e-5) proj = projectPerp(if (@abs(tans[0].y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(0, 0, 1), tans[0]);
        break :blk safeNorm(proj, Vec3.init(0, 0, 1));
    };

    const nr: usize = if (st.prof == .blade6) 6 else 4;
    const is_ribbon = (st.prof == .ribbon4);
    var rings: [21][6]u32 = undefined;
    for (0..n + 1) |i| {
        const fr = addLockStationFrame(pts[0 .. n + 1], tans[0 .. n + 1], st, i, n, &cur_out);
        const t = fr.t;
        const w_env = if (is_ribbon) (0.55 + 0.45 * smoothstep(0.0, 0.25, t)) * (1.0 - 0.65 * smoothstep(0.84, 1.0, t)) else widthEnvelope(t, st.rw, st.pt, st.tp);
        const hw = @max(st.w * w_env, if (nr == 6) st.tip_min * 1.15 else st.tip_min);
        const ht = @max(st.t * (if (nr == 6) (0.24 + 0.76 * w_env) else if (is_ribbon) @as(f32, 0.85) else (0.28 + 0.72 * w_env)), if (nr == 6) st.tip_min else st.tip_min * 0.85);
        const p_w = hf.origin.add(pts[i]);
        const vv = lerp(st.v0, st.v1, t);
        const out_w = (if (nr == 6) (0.00028 + 0.00142 * smoothstep(0.0, 0.20, t) * (0.34 + 0.66 * w_env)) else (0.00025 + 0.00125 * smoothstep(0.0, 0.18, t) * (0.35 + 0.65 * w_env))) * st.os;
        if (nr == 6) {
            const offsets = [6]Vec3{ fr.out.mul(ht * (1.0 + st.camber)), fr.side.mul(hw * 0.62).add(fr.out.mul(ht * (0.64 + st.camber * 0.35))), fr.side.mul(hw).add(fr.out.mul(-ht * 0.16)), fr.out.mul(-ht * 0.56), fr.side.mul(-hw).add(fr.out.mul(-ht * 0.16)), fr.side.mul(-hw * 0.62).add(fr.out.mul(ht * (0.64 + st.camber * 0.35))) };
            const us = [6]f32{ 0.50, 0.78, 1.00, 0.50, 0.00, 0.22 };
            for (0..6) |k| rings[i][k] = try addBone1Vert(mesh, p_w.add(offsets[k]), .{ us[k] + st.uo, vv }, if (k == 3) out_w * 0.50 else out_w, if (k == 3) st.sw * 0.55 else st.sw, 0.0, .head);
        } else {
            const offsets = [4]Vec3{ fr.out.mul(ht * (1.0 + st.camber)), fr.side.mul(hw).add(fr.out.mul(-ht * 0.10)), fr.out.mul(-ht * (if (is_ribbon) @as(f32, 1.0) else 0.66)), fr.side.mul(-hw).add(fr.out.mul(-ht * 0.10)) };
            const us = [4]f32{ 0.50, 1.00, 0.50, 0.00 };
            for (0..4) |k| rings[i][k] = try addBone1Vert(mesh, p_w.add(offsets[k]), .{ us[k] + st.uo, vv }, out_w, st.sw, 0.0, .head);
        }
    }

    for (0..n) |i| {
        const tip_fade: f32 = if (nr == 6) 1.0 - 0.35 * smoothstep(0.75, 1.0, (@as(f32, @floatFromInt(i)) + 0.5) / @as(f32, @floatFromInt(n))) else 1.0;
        const edge_a: usize = if (nr == 6) 2 else 1;
        const edge_b: usize = if (nr == 6) 4 else 3;
        for (0..nr) |k| {
            const nk = (k + 1) % nr;
            const c_l: f32 = if (k == edge_a or k == edge_b) st.edge * tip_fade else if (k == 0) st.ridge * tip_fade else 0.0;
            const c_r: f32 = if (nk == edge_a or nk == edge_b) st.edge * tip_fade else if (nk == 0) st.ridge * tip_fade else 0.0;
            _ = try mesh.addQuad(.{ .v = .{ rings[i][k], rings[i][nk], rings[i + 1][nk], rings[i + 1][k] }, .crease = .{ 0.0, c_r, 0.0, c_l }, .region = st.reg });
        }
    }
    const caps: []const [4]u32 = if (nr == 6)
        &.{ .{ rings[0][3], rings[0][2], rings[0][1], rings[0][0] }, .{ rings[0][5], rings[0][4], rings[0][3], rings[0][0] }, .{ rings[n][0], rings[n][1], rings[n][2], rings[n][3] }, .{ rings[n][0], rings[n][3], rings[n][4], rings[n][5] } }
    else
        &.{ .{ rings[0][3], rings[0][2], rings[0][1], rings[0][0] }, .{ rings[n][0], rings[n][1], rings[n][2], rings[n][3] } };
    for (caps) |qv| _ = try mesh.addQuad(.{ .v = qv, .region = st.reg });
}

pub fn addHairLocks(mesh: *QuadMesh, hf: anytype, locks: []const LockSpec) !void {
    for (locks) |st| try addHairLock(mesh, hf, st);
}

test "skin shared primitives produce valid quads and frames" {
    std.testing.refAllDecls(@This());
    std.testing.refAllDecls(Curve5);
    std.testing.refAllDecls(HandFrame);

    const DummyHead = struct {
        origin: Vec3 = .{},
        pub fn pushOutsideHead(_: @This(), p: Vec3, _: f32) Vec3 {
            return p;
        }
    };
    var mesh = QuadMesh.init(std.testing.allocator);
    defer mesh.deinit();

    const hf = HandFrame.fromWrist(Vec3.init(0.3, 1.0, 0.0), Vec3.init(0.0, -1.0, 0.0), 1.0);
    try std.testing.expect(vecLen(hf.pt(0.01, 0.0, 0.05).sub(hf.origin)) > 0.04);

    try addHairLocks(&mesh, DummyHead{}, &.{
        .{ .curve = Curve5.cubic(Vec3.init(0, 0.1, 0), Vec3.init(0, 0.05, 0.03), Vec3.init(0, 0.0, 0.05), Vec3.init(0, -0.05, 0.06)), .w = 0.012, .t = 0.004, .segs = 4, .prof = .blade6 },
        .{ .curve = Curve5.twoSpan(Vec3.init(0, 0.1, 0), Vec3.init(0, 0.06, 0.02), Vec3.init(0, 0.02, 0.04), Vec3.init(0, -0.02, 0.05), Vec3.init(0, -0.05, 0.06)), .w = 0.010, .t = 0.003, .segs = 4, .prof = .ribbon4 },
    });
    try std.testing.expect(mesh.quads.items.len > 0);
}
