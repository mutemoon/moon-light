const std = @import("std");
const math = @import("math");
const sk = @import("../skeleton.zig");
const style = @import("../style.zig");
const trim = @import("../matgen/trim.zig");

pub const Vec2 = math.Vec2;
pub const Vec3 = math.Vec3;
pub const Band = trim.Band;

fn u8f(x: f32) u8 {
    return @intFromFloat(std.math.clamp(x, 0.0, 1.0) * 255.0);
}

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
        const glow = s.glow_override orelse mt.glow;
        const metal = s.metal_override orelse mt.metal;
        const rough = s.rough_override orelse mt.rough;
        const team = s.team_override orelse (if (mt.team) @as(f32, 1.0) else 0.0);
        const nn = if (n.dot(n) > 1e-10) n.norm() else Vec3.init(0, 1, 0);
        return .{
            .p = .{ p.x, p.y, p.z },
            .n = sk.packNormal(nn.x, nn.y, nn.z),
            .uv = .{ @floatCast(uv[0]), @floatCast(uv[1]) },
            .tan = if (s.band != null) sk.packTangent(tan.x, tan.y, tan.z, tan_sign) else .{ 0, 0, 0, 0 },
            .color = .{ u8f(mt.col[0]), u8f(mt.col[1]), u8f(mt.col[2]), u8f(glow) },
            .mat = .{ u8f(metal), u8f(rough), u8f(s.ao), u8f(s.edge) },
            .bones = .{ s.bone, s.bone, @intFromEnum(s.mat), @intFromEnum(mt.fam) },
            .weights = .{ 255, 0, 0, u8f(team) },
        };
    }

    pub fn addTri(m: *CadMesh, a: Vec3, b: Vec3, c: Vec3, uva: [2]f32, uvb: [2]f32, uvc: [2]f32, s: Surf) !void {
        const e1 = b.sub(a);
        const e2 = c.sub(a);
        const n = e1.cross(e2);
        if (n.dot(n) < 1e-12) return;
        const nn = n.norm();
        const t = tangentFor(e1, e2, uva, uvb, uvc, nn);
        const base: u32 = @intCast(m.verts.items.len);
        try m.verts.appendSlice(m.gpa, &.{
            makeVertex(a, nn, uva, t.t, t.sign, s),
            makeVertex(b, nn, uvb, t.t, t.sign, s),
            makeVertex(c, nn, uvc, t.t, t.sign, s),
        });
        try m.idx.appendSlice(m.gpa, &.{ base, base + 1, base + 2 });
    }

    pub fn addQuad(m: *CadMesh, a: Vec3, b: Vec3, c: Vec3, d: Vec3, s: Surf) !void {
        const w_len = b.sub(a).len();
        if (s.isConcrete4x1()) {
            const h_len = @max(d.sub(a).len(), 0.05);
            var s_adj = s;
            const is_horiz = @abs(b.sub(a).cross(d.sub(a)).norm().y) > 0.65;
            if (s.v_sub[0] == 0.0 and s.v_sub[1] == 1.0) {
                if (is_horiz and s.band.? == .concrete_panel) {
                    s_adj.v_sub = .{ 0.22, 0.78 };
                } else if (h_len < 1.85) {
                    const frac = std.math.clamp(h_len / 2.40, 0.14, 1.0);
                    s_adj.v_sub = if (is_horiz) .{ 0.08, @min(0.92, 0.08 + frac * 0.84) } else .{ 1.0 - frac, 1.0 };
                }
            }
            const v_span = @max(s_adj.v_sub[1] - s_adj.v_sub[0], 0.05);
            const h_eff = h_len / v_span;
            const u_rep = @max(4.0 * h_eff, 0.25);
            try m.addQuadUV(a, b, c, d, 0.0, w_len / u_rep, s_adj);
            return;
        }
        try m.addQuadUV(a, b, c, d, 0.0, w_len / @max(s.u_scale, 0.05), s);
    }

    pub fn addQuadUV(m: *CadMesh, a: Vec3, b: Vec3, c: Vec3, d: Vec3, ua: f32, ub: f32, s: Surf) !void {
        const e_u = b.sub(a);
        const e_v = d.sub(a);
        const n_raw = e_u.cross(e_v);
        if (n_raw.dot(n_raw) < 1e-12) return;
        const nn = n_raw.norm();
        const t = if (e_u.dot(e_u) > 1e-10) e_u.norm() else anyPerp(nn);
        const sign: f32 = if (nn.cross(t).dot(e_v.mul(-1.0)) >= 0.0) 1.0 else -1.0;
        const vb = s.vBounds();
        const base: u32 = @intCast(m.verts.items.len);
        try m.verts.appendSlice(m.gpa, &.{
            makeVertex(a, nn, .{ ua, vb[1] }, t, sign, s),
            makeVertex(b, nn, .{ ub, vb[1] }, t, sign, s),
            makeVertex(c, nn, .{ ub, vb[0] }, t, sign, s),
            makeVertex(d, nn, .{ ua, vb[0] }, t, sign, s),
        });
        try m.idx.appendSlice(m.gpa, &.{ base, base + 1, base + 2, base, base + 2, base + 3 });
    }

    pub fn addSmoothQuad(
        m: *CadMesh,
        a: Vec3,
        b: Vec3,
        c: Vec3,
        d: Vec3,
        na: Vec3,
        nb: Vec3,
        ua: f32,
        ub: f32,
        s: Surf,
    ) !void {
        const vb = s.vBounds();
        const e_v = d.sub(a);
        const ta = anyTan(na, b.sub(a));
        const tb = anyTan(nb, b.sub(a));
        const sa: f32 = if (na.cross(ta).dot(e_v.mul(-1.0)) >= 0.0) 1.0 else -1.0;
        const sb: f32 = if (nb.cross(tb).dot(e_v.mul(-1.0)) >= 0.0) 1.0 else -1.0;
        const base: u32 = @intCast(m.verts.items.len);
        try m.verts.appendSlice(m.gpa, &.{
            makeVertex(a, na, .{ ua, vb[1] }, ta, sa, s),
            makeVertex(b, nb, .{ ub, vb[1] }, tb, sb, s),
            makeVertex(c, nb, .{ ub, vb[0] }, tb, sb, s),
            makeVertex(d, na, .{ ua, vb[0] }, ta, sa, s),
        });
        try m.idx.appendSlice(m.gpa, &.{ base, base + 1, base + 2, base, base + 2, base + 3 });
    }

    pub fn addBox(m: *CadMesh, center: Vec3, half: Vec3, side: Surf, top: Surf) !void {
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
        try m.addQuad(p000, p100, p101, p001, top);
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

        const q = struct {
            fn pt(cx: Vec3, x: f32, y: f32, z: f32) Vec3 {
                return Vec3.init(cx.x + x, cx.y + y, cx.z + z);
            }
        }.pt;

        const zp0 = q(center, -ix, -iy, half.z);
        const zp1 = q(center, ix, -iy, half.z);
        const zp2 = q(center, ix, iy, half.z);
        const zp3 = q(center, -ix, iy, half.z);
        try m.addQuad(zp0, zp1, zp2, zp3, side);
        const zm0 = q(center, ix, -iy, -half.z);
        const zm1 = q(center, -ix, -iy, -half.z);
        const zm2 = q(center, -ix, iy, -half.z);
        const zm3 = q(center, ix, iy, -half.z);
        try m.addQuad(zm0, zm1, zm2, zm3, side);
        const xp0 = q(center, half.x, -iy, iz);
        const xp1 = q(center, half.x, -iy, -iz);
        const xp2 = q(center, half.x, iy, -iz);
        const xp3 = q(center, half.x, iy, iz);
        try m.addQuad(xp0, xp1, xp2, xp3, side);
        const xm0 = q(center, -half.x, -iy, -iz);
        const xm1 = q(center, -half.x, -iy, iz);
        const xm2 = q(center, -half.x, iy, iz);
        const xm3 = q(center, -half.x, iy, -iz);
        try m.addQuad(xm0, xm1, xm2, xm3, side);
        const yp0 = q(center, -ix, half.y, iz);
        const yp1 = q(center, ix, half.y, iz);
        const yp2 = q(center, ix, half.y, -iz);
        const yp3 = q(center, -ix, half.y, -iz);
        try m.addQuad(yp0, yp1, yp2, yp3, top);
        const ym0 = q(center, -ix, -half.y, -iz);
        const ym1 = q(center, ix, -half.y, -iz);
        const ym2 = q(center, ix, -half.y, iz);
        const ym3 = q(center, -ix, -half.y, iz);
        try m.addQuad(ym0, ym1, ym2, ym3, top);

        try m.addQuad(zp1, xp0, xp3, zp2, bev_s);
        try m.addQuad(xp1, zm0, zm3, xp2, bev_s);
        try m.addQuad(zm1, xm0, xm3, zm2, bev_s);
        try m.addQuad(xm1, zp0, zp3, xm2, bev_s);

        try m.addQuad(zp3, zp2, yp1, yp0, bev_t);
        try m.addQuad(xp3, xp2, yp2, yp1, bev_t);
        try m.addQuad(zm3, zm2, yp3, yp2, bev_t);
        try m.addQuad(xm3, xm2, yp0, yp3, bev_t);

        try m.addQuad(ym3, ym2, zp1, zp0, bev_s);
        try m.addQuad(ym2, ym1, xp1, xp0, bev_s);
        try m.addQuad(ym1, ym0, zm1, zm0, bev_s);
        try m.addQuad(ym0, ym3, xm1, xm0, bev_s);

        const vb = bev_t.vBounds();
        const uv0 = [2]f32{ 0.0, vb[0] };
        const uv1 = [2]f32{ 0.05, vb[1] };
        const uv2 = [2]f32{ 0.10, vb[0] };
        try m.addTri(zp2, xp3, yp1, uv0, uv1, uv2, bev_t);
        try m.addTri(xp2, zm3, yp2, uv0, uv1, uv2, bev_t);
        try m.addTri(zm2, xm3, yp3, uv0, uv1, uv2, bev_t);
        try m.addTri(xm2, zp3, yp0, uv0, uv1, uv2, bev_t);
        try m.addTri(xp0, zp1, ym2, uv0, uv1, uv2, bev_s);
        try m.addTri(zm0, xp1, ym1, uv0, uv1, uv2, bev_s);
        try m.addTri(xm0, zm1, ym0, uv0, uv1, uv2, bev_s);
        try m.addTri(zp0, xm1, ym3, uv0, uv1, uv2, bev_s);
    }

    pub fn transformRange(m: *CadMesh, start_v: usize, offset: Vec3, yaw: f32) void {
        const ca = @cos(yaw);
        const sa = @sin(yaw);
        for (m.verts.items[start_v..]) |*vt| {
            const x = vt.p[0];
            const z = vt.p[2];
            vt.p[0] = x * ca + z * sa + offset.x;
            vt.p[1] += offset.y;
            vt.p[2] = -x * sa + z * ca + offset.z;
            const n = sk.unpackNormal(vt.n);
            vt.n = sk.packNormal(n[0] * ca + n[2] * sa, n[1], -n[0] * sa + n[2] * ca);
            if (vt.tan[3] != 0) {
                const tx = @as(f32, @floatFromInt(vt.tan[0])) / 127.0;
                const ty = @as(f32, @floatFromInt(vt.tan[1])) / 127.0;
                const tz = @as(f32, @floatFromInt(vt.tan[2])) / 127.0;
                const sg = @as(f32, @floatFromInt(vt.tan[3])) / 127.0;
                vt.tan = sk.packTangent(tx * ca + tz * sa, ty, -tx * sa + tz * ca, sg);
            }
        }
    }

    pub fn applyGroundAO(m: *CadMesh, start_v: usize, floor_y: f32, span: f32, min_k: f32) void {
        for (m.verts.items[start_v..]) |*vt| {
            const h = std.math.clamp((vt.p[1] - floor_y) / @max(span, 0.05), 0.0, 1.0);
            const k = min_k + (1.0 - min_k) * (h * h * (3.0 - 2.0 * h));
            const cur = @as(f32, @floatFromInt(vt.mat[2])) / 255.0;
            vt.mat[2] = u8f(cur * k);
        }
    }
};

fn anyPerp(n: Vec3) Vec3 {
    const up = if (@abs(n.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(1, 0, 0);
    return up.cross(n).norm();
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
    const t_raw = e1.mul(dv2 * inv).sub(e2.mul(dv1 * inv));
    const b_raw = e2.mul(du1 * inv).sub(e1.mul(du2 * inv));
    const t = anyTan(n, t_raw);
    const sign: f32 = if (n.cross(t).dot(b_raw) >= 0.0) 1.0 else -1.0;
    return .{ .t = t, .sign = sign };
}
