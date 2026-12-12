const std = @import("std");
const math = @import("math");
const sk = @import("../skeleton.zig");
const style = @import("../style.zig");
const trim = @import("../matgen/trim.zig");

pub const Vec2 = math.Vec2;
pub const Vec3 = math.Vec3;
pub const Band = trim.Band;
pub const Mat = style.Mat;
pub fn sf(m: Mat, b: ?Band, u: f32, ao: f32) Surf {
    return .{ .mat = m, .band = b, .u_scale = u, .ao = ao };
}
fn u8f(x: f32) u8 {
    return @intFromFloat(std.math.clamp(x, 0.0, 1.0) * 255.0);
}
const v3 = Vec3.init;

pub const Surf = struct {
    mat: style.Mat,
    band: ?Band = null,
    u_scale: f32 = 1.0,
    v_sub: [2]f32 = .{ 0.0, 1.0 },
    ao: f32 = 0.96,
    edge: f32 = 0.50,
    bone: u8 = 0,
    team_override: ?f32 = null,
    rough_override: ?f32 = null,
    metal_override: ?f32 = null,
    glow_override: ?f32 = null,
    pub fn isConcrete4x1(s: Surf) bool {
        const b = s.band orelse return false;
        return b == .concrete_panel or b == .concrete_curb or b == .ruin_concrete;
    }
    pub fn vBounds(s: Surf) [2]f32 {
        const b = s.band orelse return .{ 0.0, 0.0 };
        const r = b.vRange();
        const span = r[1] - r[0];
        return .{ r[0] + span * s.v_sub[0], r[0] + span * s.v_sub[1] };
    }
};

const box_faces = [6][4]u3{ .{ 4, 5, 6, 7 }, .{ 1, 0, 3, 2 }, .{ 5, 1, 2, 6 }, .{ 0, 4, 7, 3 }, .{ 7, 6, 2, 3 }, .{ 0, 1, 5, 4 } };

pub const CadMesh = struct {
    gpa: std.mem.Allocator,
    verts: std.ArrayList(sk.Vertex) = .empty,
    idx: std.ArrayList(u32) = .empty,
    pub fn init(gpa: std.mem.Allocator) CadMesh {
        return .{ .gpa = gpa };
    }
    pub fn deinit(m: *CadMesh) void {
        m.verts.deinit(m.gpa);
        m.idx.deinit(m.gpa);
    }
    pub fn makeVertex(p: Vec3, n: Vec3, uv: [2]f32, tan: Vec3, tan_sign: f32, s: Surf) sk.Vertex {
        const mt = style.materials.get(s.mat);
        const nn = if (n.dot(n) > 1e-10) n.norm() else v3(0, 1, 0);
        return .{ .p = .{ p.x, p.y, p.z }, .n = sk.packNormal(nn.x, nn.y, nn.z), .uv = .{ @floatCast(uv[0]), @floatCast(uv[1]) }, .tan = if (s.band != null) sk.packTangent(tan.x, tan.y, tan.z, tan_sign) else .{ 0, 0, 0, 0 }, .color = .{ u8f(mt.col[0]), u8f(mt.col[1]), u8f(mt.col[2]), u8f(s.glow_override orelse mt.glow) }, .mat = .{ u8f(s.metal_override orelse mt.metal), u8f(s.rough_override orelse mt.rough), u8f(s.ao), u8f(s.edge) }, .bones = .{ s.bone, s.bone, @backingInt(s.mat), @backingInt(mt.fam) }, .weights = .{ 255, 0, 0, u8f(s.team_override orelse (if (mt.team) @as(f32, 1.0) else 0.0)) } };
    }
    pub fn addTri(m: *CadMesh, a: Vec3, b: Vec3, c: Vec3, uva: [2]f32, uvb: [2]f32, uvc: [2]f32, s: Surf) !void {
        const e1 = b.sub(a);
        const e2 = c.sub(a);
        const n = e1.cross(e2);
        if (n.dot(n) < 1e-12) return;
        const nn = n.norm();
        const t = tangentFor(e1, e2, uva, uvb, uvc, nn);
        const base: u32 = @intCast(m.verts.items.len);
        try m.verts.appendSlice(m.gpa, &.{ makeVertex(a, nn, uva, t.t, t.sign, s), makeVertex(b, nn, uvb, t.t, t.sign, s), makeVertex(c, nn, uvc, t.t, t.sign, s) });
        try m.idx.appendSlice(m.gpa, &.{ base, base + 1, base + 2 });
    }
    pub fn addQuad(m: *CadMesh, a: Vec3, b: Vec3, c: Vec3, d: Vec3, s: Surf) !void {
        const w_len = b.sub(a).len();
        if (s.isConcrete4x1()) {
            const h_len = @max(d.sub(a).len(), 0.05);
            var sa = s;
            const horiz = @abs(b.sub(a).cross(d.sub(a)).norm().y) > 0.65;
            if (s.v_sub[0] == 0.0 and s.v_sub[1] == 1.0) {
                if (horiz and s.band.? == .concrete_panel) {
                    sa.v_sub = .{ 0.22, 0.78 };
                } else if (h_len < 1.85) {
                    const fr = std.math.clamp(h_len / 2.40, 0.14, 1.0);
                    sa.v_sub = if (horiz) .{ 0.08, @min(0.92, 0.08 + fr * 0.84) } else .{ 1.0 - fr, 1.0 };
                }
            }
            return m.addQuadUV(a, b, c, d, 0.0, w_len / @max(4.0 * (h_len / @max(sa.v_sub[1] - sa.v_sub[0], 0.05)), 0.25), sa);
        }
        try m.addQuadUV(a, b, c, d, 0.0, w_len / @max(s.u_scale, 0.05), s);
    }
    fn emitQuad(m: *CadMesh, a: Vec3, b: Vec3, c: Vec3, d: Vec3, na: Vec3, nb: Vec3, ta: Vec3, tb: Vec3, sa: f32, sb: f32, ua: f32, ub: f32, s: Surf) !void {
        const vb = s.vBounds();
        const base: u32 = @intCast(m.verts.items.len);
        try m.verts.appendSlice(m.gpa, &.{ makeVertex(a, na, .{ ua, vb[1] }, ta, sa, s), makeVertex(b, nb, .{ ub, vb[1] }, tb, sb, s), makeVertex(c, nb, .{ ub, vb[0] }, tb, sb, s), makeVertex(d, na, .{ ua, vb[0] }, ta, sa, s) });
        try m.idx.appendSlice(m.gpa, &.{ base, base + 1, base + 2, base, base + 2, base + 3 });
    }
    pub fn addQuadUV(m: *CadMesh, a: Vec3, b: Vec3, c: Vec3, d: Vec3, ua: f32, ub: f32, s: Surf) !void {
        const eu = b.sub(a);
        const ev = d.sub(a);
        const nr = eu.cross(ev);
        if (nr.dot(nr) < 1e-12) return;
        const nn = nr.norm();
        const t = if (eu.dot(eu) > 1e-10) eu.norm() else anyPerp(nn);
        const sgn: f32 = if (nn.cross(t).dot(ev.mul(-1.0)) >= 0.0) 1.0 else -1.0;
        try emitQuad(m, a, b, c, d, nn, nn, t, t, sgn, sgn, ua, ub, s);
    }
    pub fn addSmoothQuad(m: *CadMesh, a: Vec3, b: Vec3, c: Vec3, d: Vec3, na: Vec3, nb: Vec3, ua: f32, ub: f32, s: Surf) !void {
        const ev = d.sub(a);
        const ta = anyTan(na, b.sub(a));
        const tb = anyTan(nb, b.sub(a));
        try emitQuad(m, a, b, c, d, na, nb, ta, tb, if (na.cross(ta).dot(ev.mul(-1.0)) >= 0.0) 1.0 else -1.0, if (nb.cross(tb).dot(ev.mul(-1.0)) >= 0.0) 1.0 else -1.0, ua, ub, s);
    }
    pub fn addBox(m: *CadMesh, center: Vec3, half: Vec3, side: Surf, top: Surf) !void {
        const s0 = center.sub(half);
        const s1 = center.add(half);
        const c = [8]Vec3{ v3(s0.x, s0.y, s0.z), v3(s1.x, s0.y, s0.z), v3(s1.x, s1.y, s0.z), v3(s0.x, s1.y, s0.z), v3(s0.x, s0.y, s1.z), v3(s1.x, s0.y, s1.z), v3(s1.x, s1.y, s1.z), v3(s0.x, s1.y, s1.z) };
        for (box_faces, 0..) |f, fi| try m.addQuad(c[f[0]], c[f[1]], c[f[2]], c[f[3]], if (fi >= 4) top else side);
    }
    pub fn addBoxBeveled(m: *CadMesh, center: Vec3, half: Vec3, bevel: f32, side: Surf, top: Surf) !void {
        const b = @min(bevel, @min(half.x, @min(half.y, half.z)) * 0.45);
        if (b < 0.0015) return m.addBox(center, half, side, top);
        const ix = half.x - b;
        const iy = half.y - b;
        const iz = half.z - b;
        var bev_s = side;
        bev_s.edge = @min(1.0, side.edge + 0.24);
        var bev_t = top;
        bev_t.edge = @min(1.0, top.edge + 0.24);
        const sides = [4][4]Vec3{
            .{ center.add(v3(-ix, -iy, half.z)), center.add(v3(ix, -iy, half.z)), center.add(v3(ix, iy, half.z)), center.add(v3(-ix, iy, half.z)) },
            .{ center.add(v3(half.x, -iy, iz)), center.add(v3(half.x, -iy, -iz)), center.add(v3(half.x, iy, -iz)), center.add(v3(half.x, iy, iz)) },
            .{ center.add(v3(ix, -iy, -half.z)), center.add(v3(-ix, -iy, -half.z)), center.add(v3(-ix, iy, -half.z)), center.add(v3(ix, iy, -half.z)) },
            .{ center.add(v3(-half.x, -iy, -iz)), center.add(v3(-half.x, -iy, iz)), center.add(v3(-half.x, iy, iz)), center.add(v3(-half.x, iy, -iz)) },
        };
        const yp = [4]Vec3{ center.add(v3(-ix, half.y, iz)), center.add(v3(ix, half.y, iz)), center.add(v3(ix, half.y, -iz)), center.add(v3(-ix, half.y, -iz)) };
        const ym = [4]Vec3{ center.add(v3(-ix, -half.y, -iz)), center.add(v3(ix, -half.y, -iz)), center.add(v3(ix, -half.y, iz)), center.add(v3(-ix, -half.y, iz)) };
        for ([4]usize{ 0, 2, 1, 3 }) |si| try m.addQuad(sides[si][0], sides[si][1], sides[si][2], sides[si][3], side);
        try m.addQuad(yp[0], yp[1], yp[2], yp[3], top);
        try m.addQuad(ym[0], ym[1], ym[2], ym[3], top);
        const vb = bev_t.vBounds();
        const uv = [3][2]f32{ .{ 0.0, vb[0] }, .{ 0.05, vb[1] }, .{ 0.10, vb[0] } };
        for (0..4) |i| try m.addQuad(sides[i][1], sides[(i + 1) % 4][0], sides[(i + 1) % 4][3], sides[i][2], bev_s);
        for (0..4) |i| try m.addQuad(sides[i][3], sides[i][2], yp[(i + 1) % 4], yp[i], bev_t);
        for (0..4) |i| try m.addQuad(ym[3 - i], ym[(6 - i) % 4], sides[i][1], sides[i][0], bev_s);
        for (0..4) |i| try m.addTri(sides[i][2], sides[(i + 1) % 4][3], yp[(i + 1) % 4], uv[0], uv[1], uv[2], bev_t);
        for (0..4) |i| try m.addTri(sides[(i + 1) % 4][0], sides[i][1], ym[(6 - i) % 4], uv[0], uv[1], uv[2], bev_s);
    }
    pub fn transformRange(m: *CadMesh, start_v: usize, offset: Vec3, yaw: f32) void {
        const ca = @cos(yaw);
        const sa = @sin(yaw);
        for (m.verts.items[start_v..]) |*vt| {
            const x = vt.p[0];
            const z = vt.p[2];
            vt.p = .{ x * ca + z * sa + offset.x, vt.p[1] + offset.y, -x * sa + z * ca + offset.z };
            const n = sk.unpackNormal(vt.n);
            vt.n = sk.packNormal(n[0] * ca + n[2] * sa, n[1], -n[0] * sa + n[2] * ca);
            if (vt.tan[3] != 0) {
                const tx = @as(f32, @floatFromInt(vt.tan[0])) / 127.0;
                const ty = @as(f32, @floatFromInt(vt.tan[1])) / 127.0;
                const tz = @as(f32, @floatFromInt(vt.tan[2])) / 127.0;
                vt.tan = sk.packTangent(tx * ca + tz * sa, ty, -tx * sa + tz * ca, @as(f32, @floatFromInt(vt.tan[3])) / 127.0);
            }
        }
    }
    pub fn applyGroundAO(m: *CadMesh, start_v: usize, floor_y: f32, span: f32, min_k: f32) void {
        for (m.verts.items[start_v..]) |*vt| {
            const h = std.math.clamp((vt.p[1] - floor_y) / @max(span, 0.05), 0.0, 1.0);
            vt.mat[2] = u8f((@as(f32, @floatFromInt(vt.mat[2])) / 255.0) * (min_k + (1.0 - min_k) * (h * h * (3.0 - 2.0 * h))));
        }
    }
};

fn anyPerp(n: Vec3) Vec3 {
    return (if (@abs(n.y) < 0.9) v3(0, 1, 0) else v3(1, 0, 0)).cross(n).norm();
}
fn anyTan(n: Vec3, hint: Vec3) Vec3 {
    const p = hint.sub(n.mul(n.dot(hint)));
    return if (p.dot(p) > 1e-10) p.norm() else anyPerp(n);
}

fn tangentFor(e1: Vec3, e2: Vec3, uva: [2]f32, uvb: [2]f32, uvc: [2]f32, n: Vec3) struct { t: Vec3, sign: f32 } {
    const du1 = uvb[0] - uva[0];
    const dv1 = uvb[1] - uva[1];
    const du2 = uvc[0] - uva[0];
    const dv2 = uvc[1] - uva[1];
    const det = du1 * dv2 - du2 * dv1;
    if (@abs(det) < 1e-8) return .{ .t = anyPerp(n), .sign = 1.0 };
    const inv = 1.0 / det;
    const t = anyTan(n, e1.mul(dv2 * inv).sub(e2.mul(dv1 * inv)));
    return .{ .t = t, .sign = if (n.cross(t).dot(e2.mul(du1 * inv).sub(e1.mul(du2 * inv))) >= 0.0) 1.0 else -1.0 };
}

test "CadMesh.transformRange rotates and translates without RLS aliasing" {
    var m = CadMesh.init(std.testing.allocator);
    defer m.deinit();
    const surf = sf(.clay, null, 1.0, 1.0);
    try m.verts.append(m.gpa, CadMesh.makeVertex(v3(3.0, 1.5, -2.0), v3(0, 1, 0), .{ 0, 0 }, v3(1, 0, 0), 1.0, surf));
    const yaw1: f32 = std.math.pi * 0.25;
    m.transformRange(0, v3(134.5, 2.0, -13.5), yaw1);
    const ca1 = @cos(yaw1);
    const sa1 = @sin(yaw1);
    try std.testing.expectApproxEqAbs(@as(f32, 3.0 * ca1 + (-2.0) * sa1 + 134.5), m.verts.items[0].p[0], 1e-4);
    try std.testing.expectApproxEqAbs(@as(f32, 3.5), m.verts.items[0].p[1], 1e-4);
    try std.testing.expectApproxEqAbs(@as(f32, -3.0 * sa1 + (-2.0) * ca1 - 13.5), m.verts.items[0].p[2], 1e-4);

    try m.verts.append(m.gpa, CadMesh.makeVertex(v3(4.0, 0.5, 1.0), v3(0, 1, 0), .{ 0, 0 }, v3(1, 0, 0), 1.0, surf));
    m.transformRange(1, v3(10.0, 0.0, -25.0), std.math.pi * 0.5);
    try std.testing.expectApproxEqAbs(@as(f32, 11.0), m.verts.items[1].p[0], 1e-4);
    try std.testing.expectApproxEqAbs(@as(f32, 0.5), m.verts.items[1].p[1], 1e-4);
    try std.testing.expectApproxEqAbs(@as(f32, -29.0), m.verts.items[1].p[2], 1e-4);
}
