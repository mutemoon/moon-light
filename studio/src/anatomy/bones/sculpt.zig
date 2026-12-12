const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const ansur = @import("../../core/ansur2.zig");
const qm = @import("../../core/quadmesh.zig");
const jobs = @import("../../core/jobs.zig");
const sys = @import("../system.zig");

pub const Vec3 = math.Vec3;
pub const QuadMesh = qm.QuadMesh;
pub const Vertex = qm.Vertex;
pub const Region = spec.Region;
pub const Bone = spec.Bone;
pub const AnatPart = spec.AnatPart;
pub const LandmarkAtlas = ansur.LandmarkAtlas;

pub const clamp01 = sys.clamp01;
pub const lerp = sys.lerp;
pub const lerpV = sys.lerpV;
pub const vecLen = sys.vecLen;
pub const safeNorm = sys.safeNorm;
pub const projectPerp = sys.projectPerp;
pub const hermite = sys.hermite;
pub const evalCatmullRom = sys.evalCatmullRom;

pub fn stampPart(mesh: *QuadMesh, start_v: usize, part: AnatPart) void {
    const pid: u8 = @backingInt(part);
    for (mesh.verts.items[start_v..]) |*v| {
        v.bones[0] = pid;
        v.bones[1] = pid;
    }
}

pub inline fn smoothstep(e0: f32, e1: f32, x: f32) f32 {
    const t = std.math.clamp((x - e0) / (e1 - e0), 0.0, 1.0);
    return t * t * (3.0 - 2.0 * t);
}
pub inline fn smin(a: f32, b: f32, k: f32) f32 {
    if (k <= 1e-6) return @min(a, b);
    const h = std.math.clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return b * (1.0 - h) + a * h - k * h * (1.0 - h);
}
pub inline fn smax(a: f32, b: f32, k: f32) f32 {
    return -smin(-a, -b, k);
}
pub inline fn sdSub(a: f32, b: f32, k: f32) f32 {
    return smax(a, -b, k);
}
pub inline fn sdSphere(p: Vec3, c: Vec3, r: f32) f32 {
    const d = p.sub(c);
    return @sqrt(d.dot(d)) - r;
}
inline fn ellNormDist(x: f32, y: f32, z: f32, rx: f32, ry: f32, rz: f32) f32 {
    const k0 = @sqrt((x / rx) * (x / rx) + (y / ry) * (y / ry) + (z / rz) * (z / rz));
    if (k0 < 1e-5) return -@min(rx, @min(ry, rz));
    const k1 = @sqrt((x / (rx * rx)) * (x / (rx * rx)) + (y / (ry * ry)) * (y / (ry * ry)) + (z / (rz * rz)) * (z / (rz * rz)));
    return k0 * (k0 - 1.0) / @max(k1, 1e-6);
}
pub inline fn sdEllipsoid(p: Vec3, c: Vec3, rad: Vec3) f32 {
    const q = p.sub(c);
    return ellNormDist(q.x, q.y, q.z, @max(rad.x, 1e-4), @max(rad.y, 1e-4), @max(rad.z, 1e-4));
}
pub inline fn sdEllipsoidFrame(p: Vec3, c: Vec3, ux: Vec3, uy: Vec3, uz: Vec3, rad: Vec3) f32 {
    const d = p.sub(c);
    return sdEllipsoid(Vec3.init(d.dot(ux), d.dot(uy), d.dot(uz)), Vec3{}, rad);
}
pub inline fn sdCapsule(p: Vec3, a: Vec3, b: Vec3, r: f32) f32 {
    const pa = p.sub(a);
    const ba = b.sub(a);
    const ba2 = ba.dot(ba);
    const h = if (ba2 > 1e-10) std.math.clamp(pa.dot(ba) / ba2, 0.0, 1.0) else 0.0;
    const d = pa.sub(ba.mul(h));
    return @sqrt(d.dot(d)) - r;
}
pub inline fn sdRoundCone(p: Vec3, a: Vec3, b: Vec3, ra: f32, rb: f32) f32 {
    const ba = b.sub(a);
    const l2 = ba.dot(ba);
    if (l2 < 1e-10) return sdSphere(p, a, @max(ra, rb));
    const rr = ra - rb;
    const a2 = l2 - rr * rr;
    if (a2 <= 1e-10) return @min(sdSphere(p, a, ra), sdSphere(p, b, rb));
    const il2 = 1.0 / l2;
    const pa = p.sub(a);
    const y = pa.dot(ba);
    const z = y - l2;
    const x_v = pa.mul(l2).sub(ba.mul(y));
    const x2 = x_v.dot(x_v);
    const y2 = y * y * l2;
    const z2 = z * z * l2;
    const k = std.math.sign(rr) * rr * rr * x2;
    if (std.math.sign(z) * a2 * z2 > k) return @sqrt(x2 + z2) * il2 - rb;
    if (std.math.sign(y) * a2 * y2 < k) return @sqrt(x2 + y2) * il2 - ra;
    return (@sqrt(x2 * a2 * il2) + y * rr) * il2 - ra;
}
pub inline fn sdFlatCapsule(p: Vec3, a: Vec3, b: Vec3, flat_axis: Vec3, r_wide_a: f32, r_wide_b: f32, r_thin_a: f32, r_thin_b: f32) f32 {
    const ab = b.sub(a);
    const ab2 = ab.dot(ab);
    const t = if (ab2 > 1e-10) std.math.clamp(p.sub(a).dot(ab) / ab2, 0.0, 1.0) else 0.0;
    const rel = p.sub(a.add(ab.mul(t)));
    const tan = if (ab2 > 1e-10) ab.mul(1.0 / @sqrt(ab2)) else Vec3.init(0, 1, 0);
    const ax = sys.stepTubeAxis(tan, flat_axis, 1e-6);
    const ru = @max(r_wide_a + (r_wide_b - r_wide_a) * t, 0.001);
    const rv = @max(r_thin_a + (r_thin_b - r_thin_a) * t, 0.001);
    return ellNormDist(rel.dot(ax.u), rel.dot(ax.v), rel.dot(tan), ru, rv, @min(ru, rv));
}
pub inline fn sdRoundBox(p: Vec3, c: Vec3, half: Vec3, r: f32) f32 {
    const d = p.sub(c);
    const qx = @abs(d.x) - half.x;
    const qy = @abs(d.y) - half.y;
    const qz = @abs(d.z) - half.z;
    const ox = @max(qx, 0.0);
    const oy = @max(qy, 0.0);
    const oz = @max(qz, 0.0);
    return @sqrt(ox * ox + oy * oy + oz * oz) + @min(@max(qx, @max(qy, qz)), 0.0) - r;
}
pub inline fn sdBoxFrame(p: Vec3, c: Vec3, ux: Vec3, uy: Vec3, uz: Vec3, half: Vec3, r: f32) f32 {
    const d = p.sub(c);
    return sdRoundBox(Vec3.init(d.dot(ux), d.dot(uy), d.dot(uz)), Vec3{}, half, r);
}
pub inline fn sdTorus(p: Vec3, c: Vec3, axis: Vec3, major_r: f32, minor_r: f32) f32 {
    const d = p.sub(c);
    const ax = axis.norm();
    const h = d.dot(ax);
    const radial_v = d.sub(ax.mul(h));
    const qx = @sqrt(radial_v.dot(radial_v)) - major_r;
    return @sqrt(qx * qx + h * h) - minor_r;
}
pub inline fn sdTrianglePlate(p: Vec3, a: Vec3, b: Vec3, c: Vec3, half_thick: f32) f32 {
    const ba = b.sub(a);
    const pa = p.sub(a);
    const cb = c.sub(b);
    const pb = p.sub(b);
    const ac = a.sub(c);
    const pc = p.sub(c);
    const nor = ba.cross(ac);
    const nor2 = nor.dot(nor);
    if (nor2 < 1e-12) return sdCapsule(p, a, b, half_thick);
    const s0: i32 = if (ba.cross(nor).dot(pa) >= 0.0) 1 else -1;
    const s1: i32 = if (cb.cross(nor).dot(pb) >= 0.0) 1 else -1;
    const s2: i32 = if (ac.cross(nor).dot(pc) >= 0.0) 1 else -1;
    var d2: f32 = 0.0;
    if (s0 + s1 + s2 != 3 and s0 + s1 + s2 != -3) {
        const edge2 = struct {
            fn run(ev: Vec3, pv: Vec3) f32 {
                const v = ev.mul(std.math.clamp(ev.dot(pv) / @max(ev.dot(ev), 1e-10), 0.0, 1.0)).sub(pv);
                return v.dot(v);
            }
        }.run;
        d2 = @min(edge2(ba, pa), @min(edge2(cb, pb), edge2(ac, pc)));
    } else {
        const dn = nor.dot(pa);
        d2 = dn * dn / nor2;
    }
    return @sqrt(d2) - half_thick;
}
pub inline fn sdPlane(p: Vec3, pt: Vec3, normal: Vec3) f32 {
    return p.sub(pt).dot(normal.norm());
}
pub inline fn sdExtrudeY(d2d: f32, y: f32, y0: f32, y1: f32) f32 {
    const cy = @max(y0 - y, y - y1);
    const ex = @max(d2d, 0.0);
    const ey = @max(cy, 0.0);
    return @sqrt(ex * ex + ey * ey) + @min(@max(d2d, cy), 0.0);
}
pub fn sdRoundConeChain(p: Vec3, pts: []const Vec3, rads: []const f32, k: f32) f32 {
    var d = sdRoundCone(p, pts[0], pts[1], rads[0], rads[1]);
    for (1..pts.len - 1) |i| d = smin(d, sdRoundCone(p, pts[i], pts[i + 1], rads[i], rads[i + 1]), k);
    return d;
}
pub fn sdFlatCapChain(p: Vec3, pts: []const Vec3, ax: Vec3, rw: []const f32, rt: []const f32, k: f32) f32 {
    var d = sdFlatCapsule(p, pts[0], pts[1], ax, rw[0], rw[1], rt[0], rt[1]);
    for (1..pts.len - 1) |i| d = smin(d, sdFlatCapsule(p, pts[i], pts[i + 1], ax, rw[i], rw[i + 1], rt[i], rt[i + 1]), k);
    return d;
}

pub const SdfKind = enum(u8) { sph, ell, ell_f, cap, cone, fcap, box, box_f, torus, tri, plane, push, pop };
pub const SdfMode = enum(u8) { set, min, smin, max, smax, sub, sub_hard };
pub const SdfOp = struct { kind: SdfKind, mode: SdfMode = .smin, k: f32 = 0.0, a: Vec3 = .{}, b: Vec3 = .{}, c: Vec3 = .{}, d: Vec3 = .{}, e: Vec3 = .{}, r: [4]f32 = .{ 0, 0, 0, 0 } };

inline fn combineSdf(mode: SdfMode, acc: f32, d: f32, k: f32) f32 {
    return switch (mode) {
        .set => d,
        .min => @min(acc, d),
        .smin => smin(acc, d, k),
        .max => @max(acc, d),
        .smax => smax(acc, d, k),
        .sub => sdSub(acc, d, k),
        .sub_hard => @max(acc, -d),
    };
}

pub fn evalSdfOps(ops: []const SdfOp, initial: f32, p: Vec3) f32 {
    var acc = initial;
    var stk: [8]f32 = undefined;
    var sp: usize = 0;
    for (ops) |op| {
        if (op.kind == .push) {
            stk[sp] = acc;
            sp += 1;
            acc = 1e6;
        } else if (op.kind == .pop) {
            sp -= 1;
            acc = combineSdf(op.mode, stk[sp], acc, op.k);
        } else acc = combineSdf(op.mode, acc, switch (op.kind) {
            .sph => sdSphere(p, op.a, op.r[0]),
            .ell => sdEllipsoid(p, op.a, op.b),
            .ell_f => sdEllipsoidFrame(p, op.a, op.b, op.c, op.d, op.e),
            .cap => sdCapsule(p, op.a, op.b, op.r[0]),
            .cone => sdRoundCone(p, op.a, op.b, op.r[0], op.r[1]),
            .fcap => sdFlatCapsule(p, op.a, op.b, op.c, op.r[0], op.r[1], op.r[2], op.r[3]),
            .box => sdRoundBox(p, op.a, op.b, op.r[0]),
            .box_f => sdBoxFrame(p, op.a, op.b, op.c, op.d, op.e, op.r[0]),
            .torus => sdTorus(p, op.a, op.b, op.r[0], op.r[1]),
            .tri => sdTrianglePlate(p, op.a, op.b, op.c, op.r[0]),
            .plane => sdPlane(p, op.a, op.b),
            .push, .pop => unreachable,
        }, op.k);
    }
    return acc;
}

pub fn OpBuf(comptime max_ops: usize) type {
    return struct {
        ops: [max_ops]SdfOp = undefined,
        len: usize = 0,

        pub fn slice(self: *const @This()) []const SdfOp {
            return self.ops[0..self.len];
        }
        pub fn add(self: *@This(), op: SdfOp) void {
            std.debug.assert(self.len < max_ops);
            self.ops[self.len] = op;
            self.len += 1;
        }
        pub fn push(self: *@This()) void {
            self.add(.{ .kind = .push });
        }
        pub fn pop(self: *@This(), mode: SdfMode, k: f32) void {
            self.add(.{ .kind = .pop, .mode = mode, .k = k });
        }
        pub fn sph(self: *@This(), mode: SdfMode, k: f32, c: Vec3, r: f32) void {
            self.add(.{ .kind = .sph, .mode = mode, .k = k, .a = c, .r = .{ r, 0, 0, 0 } });
        }
        pub fn ell(self: *@This(), mode: SdfMode, k: f32, c: Vec3, rad: Vec3) void {
            self.add(.{ .kind = .ell, .mode = mode, .k = k, .a = c, .b = rad });
        }
        pub fn ellF(self: *@This(), mode: SdfMode, k: f32, c: Vec3, ux: Vec3, uy: Vec3, uz: Vec3, rad: Vec3) void {
            self.add(.{ .kind = .ell_f, .mode = mode, .k = k, .a = c, .b = ux, .c = uy, .d = uz, .e = rad });
        }
        pub fn cap(self: *@This(), mode: SdfMode, k: f32, a: Vec3, b: Vec3, r: f32) void {
            self.add(.{ .kind = .cap, .mode = mode, .k = k, .a = a, .b = b, .r = .{ r, 0, 0, 0 } });
        }
        pub fn cone(self: *@This(), mode: SdfMode, k: f32, a: Vec3, b: Vec3, ra: f32, rb: f32) void {
            self.add(.{ .kind = .cone, .mode = mode, .k = k, .a = a, .b = b, .r = .{ ra, rb, 0, 0 } });
        }
        pub fn fcap(self: *@This(), mode: SdfMode, k: f32, a: Vec3, b: Vec3, ax: Vec3, rwa: f32, rwb: f32, rta: f32, rtb: f32) void {
            self.add(.{ .kind = .fcap, .mode = mode, .k = k, .a = a, .b = b, .c = ax, .r = .{ rwa, rwb, rta, rtb } });
        }
        pub fn box(self: *@This(), mode: SdfMode, k: f32, c: Vec3, half: Vec3, r: f32) void {
            self.add(.{ .kind = .box, .mode = mode, .k = k, .a = c, .b = half, .r = .{ r, 0, 0, 0 } });
        }
        pub fn boxF(self: *@This(), mode: SdfMode, k: f32, c: Vec3, ux: Vec3, uy: Vec3, uz: Vec3, half: Vec3, r: f32) void {
            self.add(.{ .kind = .box_f, .mode = mode, .k = k, .a = c, .b = ux, .c = uy, .d = uz, .e = half, .r = .{ r, 0, 0, 0 } });
        }
        pub fn torus(self: *@This(), mode: SdfMode, k: f32, c: Vec3, ax: Vec3, maj: f32, minor: f32) void {
            self.add(.{ .kind = .torus, .mode = mode, .k = k, .a = c, .b = ax, .r = .{ maj, minor, 0, 0 } });
        }
        pub fn tri(self: *@This(), mode: SdfMode, k: f32, a: Vec3, b: Vec3, c: Vec3, ht: f32) void {
            self.add(.{ .kind = .tri, .mode = mode, .k = k, .a = a, .b = b, .c = c, .r = .{ ht, 0, 0, 0 } });
        }
        pub fn plane(self: *@This(), mode: SdfMode, k: f32, pt: Vec3, n: Vec3) void {
            self.add(.{ .kind = .plane, .mode = mode, .k = k, .a = pt, .b = n });
        }
        pub fn fcapGroup(self: *@This(), grp_mode: SdfMode, grp_k: f32, seg_k: f32, pts: []const Vec3, ax: Vec3, rw: []const f32, rt: []const f32) void {
            self.push();
            for (0..pts.len - 1) |i| self.fcap(if (i == 0) .set else .smin, if (i == 0) 0.0 else seg_k, pts[i], pts[i + 1], ax, rw[i], rw[i + 1], rt[i], rt[i + 1]);
            self.pop(grp_mode, grp_k);
        }
        pub fn coneGroup(self: *@This(), grp_mode: SdfMode, grp_k: f32, seg_k: f32, pts: []const Vec3, rads: []const f32) void {
            self.push();
            for (0..pts.len - 1) |i| self.cone(if (i == 0) .set else .smin, if (i == 0) 0.0 else seg_k, pts[i], pts[i + 1], rads[i], rads[i + 1]);
            self.pop(grp_mode, grp_k);
        }
        pub fn ellBatch(self: *@This(), mode: SdfMode, ks: []const f32, cs: []const Vec3, rs: []const Vec3) void {
            for (cs, rs, 0..) |c, r, i| self.ell(mode, if (ks.len == 1) ks[0] else ks[i], c, r);
        }
        pub fn planeBatch(self: *@This(), mode: SdfMode, ks: []const f32, pts: []const Vec3, ns: []const Vec3) void {
            for (pts, ns, 0..) |pt, n, i| self.plane(mode, if (ks.len == 1) ks[0] else ks[i], pt, n);
        }
    };
}

pub fn boundsOf(pts: []const Vec3) struct { min: Vec3, max: Vec3 } {
    var bmin = Vec3.init(1e9, 1e9, 1e9);
    var bmax = Vec3.init(-1e9, -1e9, -1e9);
    for (pts) |p| {
        bmin = sys.vecMin(bmin, p);
        bmax = sys.vecMax(bmax, p);
    }
    return .{ .min = bmin, .max = bmax };
}

pub fn makeFrame(dir: Vec3, up_hint: Vec3) struct { ux: Vec3, uy: Vec3, uz: Vec3 } {
    const uy = safeNorm(dir, Vec3.init(0, 1, 0));
    const ax = sys.stepTubeAxis(uy, up_hint, 1e-6);
    return .{ .ux = uy.cross(ax.v).norm(), .uy = uy, .uz = ax.v };
}

pub const AtlasXform = struct {
    atlas: *const LandmarkAtlas,
    bone: Bone,
    pub fn map(self: AtlasXform, lp: Vec3) Vec3 {
        return self.atlas.pt(self.bone, lp);
    }
};

pub const BoneFrame = struct {
    atlas: *const LandmarkAtlas,
    bone: Bone,
    origin: Vec3,
    ux: Vec3,
    uy: Vec3,
    uz: Vec3,
    pub fn fromAxes(atlas: *const LandmarkAtlas, bone: Bone, origin: Vec3, ux: Vec3, uy: Vec3, uz: Vec3) BoneFrame {
        return .{ .atlas = atlas, .bone = bone, .origin = origin, .ux = ux, .uy = uy, .uz = uz };
    }
    pub fn fromUpHint(atlas: *const LandmarkAtlas, bone: Bone, origin: Vec3, up_axis: Vec3, ant_hint: Vec3, side: f32) BoneFrame {
        const uy = up_axis.norm();
        var uz = projectPerp(ant_hint, uy);
        if (uz.dot(uz) < 1e-6) uz = Vec3.init(0, 0, 1);
        uz = uz.norm();
        return .{ .atlas = atlas, .bone = bone, .origin = origin, .ux = uy.cross(uz).norm().mul(side), .uy = uy, .uz = uz };
    }
    pub fn fromLimbSegment(atlas: *const LandmarkAtlas, bone: Bone, origin: Vec3, tip: Vec3, fwd_hint: Vec3, side: f32) BoneFrame {
        const uy = safeNorm(tip.sub(origin), Vec3.init(0, -1, 0));
        const uz = safeNorm(projectPerp(fwd_hint, uy), Vec3.init(0, 0, 1));
        const ux = safeNorm(uz.cross(uy).mul(side), Vec3.init(side, 0, 0));
        return .{ .atlas = atlas, .bone = bone, .origin = origin, .ux = ux, .uy = uy, .uz = uz };
    }
    pub inline fn bindToLocal(self: BoneFrame, bp: Vec3) Vec3 {
        const d = bp.sub(self.origin);
        return Vec3.init(d.dot(self.ux), d.dot(self.uy), d.dot(self.uz));
    }
    pub inline fn bindDirToLocal(self: BoneFrame, dir: Vec3) Vec3 {
        return Vec3.init(dir.dot(self.ux), dir.dot(self.uy), dir.dot(self.uz)).norm();
    }
    pub inline fn toBind(self: BoneFrame, lp: Vec3) Vec3 {
        return self.origin.add(self.ux.mul(lp.x)).add(self.uy.mul(lp.y)).add(self.uz.mul(lp.z));
    }
    pub inline fn toWorld(self: BoneFrame, lp: Vec3) Vec3 {
        return self.atlas.pt(self.bone, self.toBind(lp));
    }
    pub fn map(self: BoneFrame, lp: Vec3) Vec3 {
        return self.toWorld(lp);
    }
    pub inline fn needsFlip(self: BoneFrame) bool {
        return self.ux.cross(self.uy).dot(self.uz) < 0.0;
    }
};

fn sdfGrad(ctx: anytype, comptime evalFn: fn (@TypeOf(ctx), Vec3) f32, p: Vec3, eps: f32) Vec3 {
    const dx = evalFn(ctx, Vec3.init(p.x + eps, p.y, p.z)) - evalFn(ctx, Vec3.init(p.x - eps, p.y, p.z));
    const dy = evalFn(ctx, Vec3.init(p.x, p.y + eps, p.z)) - evalFn(ctx, Vec3.init(p.x, p.y - eps, p.z));
    const dz = evalFn(ctx, Vec3.init(p.x, p.y, p.z + eps)) - evalFn(ctx, Vec3.init(p.x, p.y, p.z - eps));
    const g = Vec3.init(dx, dy, dz);
    return if (g.dot(g) > 1e-14) g.norm() else Vec3.init(0, 1, 0);
}

fn projectPtsToSdf(pts: []Vec3, ctx: anytype, comptime evalFn: fn (@TypeOf(ctx), Vec3) f32, eps: f32, clamp_r: f32) void {
    const ProjCtx = struct { pts: []Vec3, ctx: @TypeOf(ctx), eps: f32, clamp_r: f32 };
    var pctx: ProjCtx = .{ .pts = pts, .ctx = ctx, .eps = eps, .clamp_r = clamp_r };
    const work = struct {
        fn run(c: *ProjCtx, s: usize, e: usize) void {
            for (s..e) |i| {
                const p = c.pts[i];
                const fp = evalFn(c.ctx, p);
                if (@abs(fp) > 1e-6) {
                    const g = sdfGrad(c.ctx, evalFn, p, c.eps);
                    c.pts[i] = p.sub(g.mul(std.math.clamp(fp, -c.clamp_r, c.clamp_r)));
                }
            }
        }
    }.run;
    jobs.parallelFor(pts.len, 64, ProjCtx, &pctx, work);
}

fn sdfVolumetricAO(ctx: anytype, comptime evalFn: fn (@TypeOf(ctx), Vec3) f32, p: Vec3, n: Vec3, base_r: f32) f32 {
    const scales = [4]f32{ 1.0, 2.4, 5.0, 9.5 };
    const weights = [4]f32{ 0.34, 0.28, 0.22, 0.16 };
    var occ: f32 = 0.0;
    for (scales, weights) |sc, w| {
        const r = base_r * sc;
        occ += w * std.math.clamp((r - evalFn(ctx, p.add(n.mul(r)))) / r, 0.0, 1.0);
    }
    return std.math.clamp(1.0 - occ * 0.78, 0.24, 1.0);
}

pub fn extractSdfMesh(gpa: std.mem.Allocator, out: *QuadMesh, bmin: Vec3, bmax: Vec3, nx: usize, ny: usize, nz: usize, ctx: anytype, comptime evalFn: fn (@TypeOf(ctx), Vec3) f32, xform_ctx: anytype, comptime xformFn: fn (@TypeOf(xform_ctx), Vec3) Vec3, smooth_iters: usize, flip_winding: bool, region: Region) !void {
    const gx = nx + 1;
    const gy = ny + 1;
    const gz = nz + 1;
    const dx = (bmax.x - bmin.x) / @as(f32, @floatFromInt(nx));
    const dy = (bmax.y - bmin.y) / @as(f32, @floatFromInt(ny));
    const dz = (bmax.z - bmin.z) / @as(f32, @floatFromInt(nz));
    const h_min = @min(dx, @min(dy, dz));
    const vals = try gpa.alloc(f32, gx * gy * gz);
    defer gpa.free(vals);
    {
        const SampleCtx = struct { vals: []f32, bmin: Vec3, dx: f32, dy: f32, dz: f32, gx: usize, gy: usize, ctx: @TypeOf(ctx) };
        var sctx: SampleCtx = .{ .vals = vals, .bmin = bmin, .dx = dx, .dy = dy, .dz = dz, .gx = gx, .gy = gy, .ctx = ctx };
        const sampleWork = struct {
            fn run(c: *SampleCtx, z0: usize, z1: usize) void {
                for (z0..z1) |iz| {
                    const pz = c.bmin.z + @as(f32, @floatFromInt(iz)) * c.dz;
                    for (0..c.gy) |iy| {
                        const py = c.bmin.y + @as(f32, @floatFromInt(iy)) * c.dy;
                        const row_off = (iz * c.gy + iy) * c.gx;
                        for (0..c.gx) |ix| c.vals[row_off + ix] = evalFn(c.ctx, Vec3.init(c.bmin.x + @as(f32, @floatFromInt(ix)) * c.dx, py, pz));
                    }
                }
            }
        }.run;
        jobs.parallelFor(gz, 2, SampleCtx, &sctx, sampleWork);
    }
    const NONE: u32 = std.math.maxInt(u32);
    const cell_vid = try gpa.alloc(u32, nx * ny * nz);
    defer gpa.free(cell_vid);
    @memset(cell_vid, NONE);
    var local_pts: std.ArrayList(Vec3) = .empty;
    defer local_pts.deinit(gpa);
    const edges = [12][2]u8{ .{ 0, 1 }, .{ 2, 3 }, .{ 4, 5 }, .{ 6, 7 }, .{ 0, 2 }, .{ 1, 3 }, .{ 4, 6 }, .{ 5, 7 }, .{ 0, 4 }, .{ 1, 5 }, .{ 2, 6 }, .{ 3, 7 } };
    const corner_off = [8][3]f32{ .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 1, 1, 0 }, .{ 0, 0, 1 }, .{ 1, 0, 1 }, .{ 0, 1, 1 }, .{ 1, 1, 1 } };
    for (0..nz) |cz| {
        for (0..ny) |cy| {
            for (0..nx) |cx| {
                var cv: [8]f32 = undefined;
                var mask: u8 = 0;
                for (0..8) |ci| {
                    const v = vals[((cz + ((ci >> 2) & 1)) * gy + (cy + ((ci >> 1) & 1))) * gx + (cx + (ci & 1))];
                    cv[ci] = v;
                    if (v < 0.0) mask |= (@as(u8, 1) << @intCast(ci));
                }
                if (mask == 0 or mask == 0xFF) continue;
                var sum = Vec3{};
                var cnt: f32 = 0;
                for (edges) |e| {
                    const va = cv[e[0]];
                    const vb = cv[e[1]];
                    if ((va < 0.0) == (vb < 0.0)) continue;
                    const denom = va - vb;
                    const t = if (@abs(denom) > 1e-8) std.math.clamp(va / denom, 0.0, 1.0) else 0.5;
                    const ca = corner_off[e[0]];
                    const cb = corner_off[e[1]];
                    sum = sum.add(Vec3.init(ca[0] + (cb[0] - ca[0]) * t, ca[1] + (cb[1] - ca[1]) * t, ca[2] + (cb[2] - ca[2]) * t));
                    cnt += 1.0;
                }
                const inv_c = 1.0 / @max(cnt, 1.0);
                cell_vid[(cz * ny + cy) * nx + cx] = @intCast(local_pts.items.len);
                try local_pts.append(gpa, Vec3.init(bmin.x + (@as(f32, @floatFromInt(cx)) + sum.x * inv_c) * dx, bmin.y + (@as(f32, @floatFromInt(cy)) + sum.y * inv_c) * dy, bmin.z + (@as(f32, @floatFromInt(cz)) + sum.z * inv_c) * dz));
            }
        }
    }
    const n_local = local_pts.items.len;
    if (n_local == 0) return;
    projectPtsToSdf(local_pts.items, ctx, evalFn, h_min * 0.45, h_min * 0.45);
    var local_quads: std.ArrayList([4]u32) = .empty;
    defer local_quads.deinit(gpa);
    const c_stride = [3]usize{ 1, nx, nx * ny };
    const v_stride = [3]usize{ 1, gx, gx * gy };
    inline for (0..3) |ax| {
        const du = c_stride[(ax + 1) % 3];
        const dv = c_stride[(ax + 2) % 3];
        const voff = v_stride[ax];
        for ((if (ax == 2) 0 else 1)..nz) |iz| {
            for ((if (ax == 1) 0 else 1)..ny) |iy| {
                for ((if (ax == 0) 0 else 1)..nx) |ix| {
                    const vi = (iz * gy + iy) * gx + ix;
                    const v0 = vals[vi];
                    const v1 = vals[vi + voff];
                    if ((v0 < 0.0) == (v1 < 0.0)) continue;
                    const base = (iz * ny + iy) * nx + ix;
                    const q = [4]u32{ cell_vid[base - dv - du], cell_vid[base - dv], cell_vid[base], cell_vid[base - du] };
                    if (q[0] == NONE or q[1] == NONE or q[2] == NONE or q[3] == NONE) continue;
                    try local_quads.append(gpa, if ((v0 >= 0.0) != flip_winding) .{ q[0], q[3], q[2], q[1] } else q);
                }
            }
        }
    }
    if (local_quads.items.len == 0) return;
    if (smooth_iters > 0) {
        const nbr_sum = try gpa.alloc(Vec3, n_local);
        defer gpa.free(nbr_sum);
        const nbr_cnt = try gpa.alloc(f32, n_local);
        defer gpa.free(nbr_cnt);
        for (0..smooth_iters) |_| {
            for ([2]f32{ 0.40, -0.41 }) |fac| {
                @memset(nbr_sum, .{});
                @memset(nbr_cnt, 0);
                for (local_quads.items) |q| {
                    for (0..4) |e| {
                        const a = q[e];
                        const b = q[(e + 1) % 4];
                        nbr_sum[a] = nbr_sum[a].add(local_pts.items[b]);
                        nbr_cnt[a] += 1.0;
                        nbr_sum[b] = nbr_sum[b].add(local_pts.items[a]);
                        nbr_cnt[b] += 1.0;
                    }
                }
                for (0..n_local) |i| {
                    if (nbr_cnt[i] > 0.5) local_pts.items[i] = local_pts.items[i].add(nbr_sum[i].mul(1.0 / nbr_cnt[i]).sub(local_pts.items[i]).mul(fac));
                }
            }
            projectPtsToSdf(local_pts.items, ctx, evalFn, h_min * 0.45, h_min * 0.50);
        }
    }
    const base_v: u32 = @intCast(out.verts.items.len);
    try out.verts.resize(gpa, base_v + n_local);
    try out.quads.ensureUnusedCapacity(gpa, local_quads.items.len);
    {
        const EmitCtx = struct { pts: []const Vec3, dst: []Vertex, ctx: @TypeOf(ctx), xform_ctx: @TypeOf(xform_ctx), eps: f32, ao_base_r: f32 };
        var ectx: EmitCtx = .{ .pts = local_pts.items, .dst = out.verts.items[base_v .. base_v + n_local], .ctx = ctx, .xform_ctx = xform_ctx, .eps = h_min * 0.5, .ao_base_r = @max(h_min * 1.15, 0.0028) };
        const emitWork = struct {
            fn run(c: *EmitCtx, s: usize, e: usize) void {
                for (s..e) |i| {
                    const lp = c.pts[i];
                    const n = sdfGrad(c.ctx, evalFn, lp, c.eps);
                    c.dst[i] = .{ .pos = xformFn(c.xform_ctx, lp), .uv = .{ 0.5, 0.5 }, .outline_w = 0.0009, .spec = 0.32, .extra = sdfVolumetricAO(c.ctx, evalFn, lp, n, c.ao_base_r) };
                }
            }
        }.run;
        jobs.parallelFor(n_local, 64, EmitCtx, &ectx, emitWork);
    }
    for (local_quads.items) |q| out.quads.appendAssumeCapacity(.{ .v = .{ base_v + q[0], base_v + q[1], base_v + q[2], base_v + q[3] }, .region = region });
}

pub fn addSculptedTube(out: *QuadMesh, pts: []const Vec3, up_hint: Vec3, radial_segs: usize, ctx: anytype, comptime profileFn: fn (@TypeOf(ctx), f32, f32) [2]f32, region: Region) !void {
    std.debug.assert(pts.len >= 2 and radial_segs >= 6 and radial_segs <= 24 and (radial_segs % 2 == 0));
    const n = pts.len;
    const nr = radial_segs;
    const rings = try out.gpa.alloc([24]u32, n + 2);
    defer out.gpa.free(rings);
    var prev_v = up_hint;
    var cap_fr: [2]struct { u: Vec3, v: Vec3, tan: Vec3 } = undefined;
    for (0..n) |i| {
        const tan = (if (i == 0) pts[1].sub(pts[0]) else if (i == n - 1) pts[i].sub(pts[i - 1]) else pts[i + 1].sub(pts[i - 1])).norm();
        const fr = sys.stepTubeAxis(tan, if (i == 0) up_hint else prev_v, 1e-6);
        prev_v = fr.v;
        if (i == 0) cap_fr[0] = .{ .u = fr.u, .v = fr.v, .tan = tan };
        if (i == n - 1) cap_fr[1] = .{ .u = fr.u, .v = fr.v, .tan = tan };
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        for (0..nr) |k| {
            const theta = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, @floatFromInt(nr)));
            const uv_off = profileFn(ctx, t, theta);
            rings[i + 1][k] = try out.addVert(.{ .pos = pts[i].add(fr.u.mul(uv_off[0])).add(fr.v.mul(uv_off[1])), .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(nr)), t }, .outline_w = 0.0009, .spec = 0.34, .extra = 0.0 });
        }
    }
    var p_buf: [2][24][2]f32 = undefined;
    var avg_r = [2]f32{ 0, 0 };
    for (0..nr) |k| {
        const theta = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, @floatFromInt(nr)));
        for ([2]f32{ 0.0, 1.0 }, 0..) |tv, ci| {
            p_buf[ci][k] = profileFn(ctx, tv, theta);
            avg_r[ci] += @sqrt(p_buf[ci][k][0] * p_buf[ci][k][0] + p_buf[ci][k][1] * p_buf[ci][k][1]);
        }
    }
    avg_r[0] /= @as(f32, @floatFromInt(nr));
    avg_r[1] /= @as(f32, @floatFromInt(nr));
    const cap_signs = [2]f32{ -1.0, 1.0 };
    const cap_rows = [2]usize{ 0, n + 1 };
    const cap_pts = [2]Vec3{ pts[0], pts[n - 1] };
    for (0..2) |ci| {
        const shift = cap_fr[ci].tan.mul(cap_signs[ci] * avg_r[ci] * 0.55);
        for (0..nr) |k| rings[cap_rows[ci]][k] = try out.addVert(.{ .pos = cap_pts[ci].add(shift).add(cap_fr[ci].u.mul(p_buf[ci][k][0] * 0.58)).add(cap_fr[ci].v.mul(p_buf[ci][k][1] * 0.58)), .uv = .{ 0.5, @floatFromInt(ci) }, .outline_w = 0.0008, .spec = 0.34 });
    }
    for (0..n + 1) |i| try out.bridgeClosed(rings[i][0..nr], rings[i + 1][0..nr], region);
    const c0 = try out.addVert(.{ .pos = pts[0].add(cap_fr[0].tan.mul(-avg_r[0] * 0.80)), .uv = .{ 0.5, 0 }, .outline_w = 0.0007 });
    const c1 = try out.addVert(.{ .pos = pts[n - 1].add(cap_fr[1].tan.mul(avg_r[1] * 0.80)), .uv = .{ 0.5, 1 }, .outline_w = 0.0007 });
    var k: usize = 0;
    while (k + 1 < nr) : (k += 2) {
        const k2 = (k + 2) % nr;
        _ = try out.addQuad(.{ .v = .{ c0, rings[0][k2], rings[0][k + 1], rings[0][k] }, .region = region });
        _ = try out.addQuad(.{ .v = .{ c1, rings[n + 1][k], rings[n + 1][k + 1], rings[n + 1][k2] }, .region = region });
    }
}

pub fn addBoneProxy(scene: *sys.AnatomyScene, name: []const u8, pts_in: []const Vec3, ru_in: []const f32, rv_in: []const f32, up_hint: Vec3) !void {
    const n = @min(pts_in.len, sys.MAX_STATIONS);
    var st: sys.AnatStrand = .{ .name = name, .layer = .bone, .n_pts = n, .pts = undefined, .ru = undefined, .rv = undefined, .up_hint = up_hint, .radial_segs = 6, .skin_blend = 0.005, .supports_skin = true, .visible = false };
    for (0..n) |i| {
        st.pts[i] = pts_in[i];
        st.ru[i] = ru_in[i];
        st.rv[i] = rv_in[i];
    }
    try scene.addStrand(st);
}

pub const ProxyBuf = struct { name: []const u8, len: u8, pts: [sys.MAX_STATIONS]Vec3 = undefined, ru: [sys.MAX_STATIONS]f32 = undefined, rv: [sys.MAX_STATIONS]f32 = undefined, up_hint: Vec3 };

fn packFixed(comptime T: type, comptime cap: usize, items: anytype, out: *[cap]T) u8 {
    switch (@typeInfo(@TypeOf(items))) {
        .@"struct" => |st| {
            comptime std.debug.assert(st.field_names.len <= cap);
            inline for (st.field_names, 0..) |fname, i| out[i] = @field(items, fname);
            return @intCast(st.field_names.len);
        },
        .array, .pointer => {
            const n = @min(items.len, cap);
            for (0..n) |i| out[i] = items[i];
            return @intCast(n);
        },
        else => @compileError("expected tuple, array, or slice"),
    }
}

pub fn proxy(name: []const u8, pts_in: anytype, ru_in: anytype, rv_in: anytype, up_hint: Vec3) ProxyBuf {
    var out: ProxyBuf = .{ .name = name, .len = 0, .up_hint = up_hint };
    const np = packFixed(Vec3, sys.MAX_STATIONS, pts_in, &out.pts);
    const nru = packFixed(f32, sys.MAX_STATIONS, ru_in, &out.ru);
    const nrv = packFixed(f32, sys.MAX_STATIONS, rv_in, &out.rv);
    std.debug.assert(np >= 2 and np == nru and np == nrv);
    out.len = np;
    return out;
}

pub fn addBoneProxies(scene: *sys.AnatomyScene, items: []const ProxyBuf) !void {
    for (items) |it| try addBoneProxy(scene, it.name, it.pts[0..it.len], it.ru[0..it.len], it.rv[0..it.len], it.up_hint);
}

pub fn addFrameRayTube(mesh: *QuadMesh, frame: BoneFrame, p_start: Vec3, p_end: Vec3, arch_h: f32, lat_base_hook: f32, n_pts: usize, radial_segs: usize, ctx: anytype, comptime profileFn: fn (@TypeOf(ctx), f32, f32) [2]f32, region: Region) !void {
    return addBowTube(mesh, frame, null, .pelvis, p_start, p_end, Vec3.init(0, 1, 0), arch_h, lat_base_hook, n_pts, radial_segs, ctx, profileFn, region);
}
pub fn addAtlasArcTube(mesh: *QuadMesh, atlas: *const LandmarkAtlas, bone: Bone, p0: Vec3, p1: Vec3, dors_ax: Vec3, bow_amt: f32, n_pts: usize, radial_segs: usize, ctx: anytype, comptime profileFn: fn (@TypeOf(ctx), f32, f32) [2]f32, region: Region) !void {
    return addBowTube(mesh, null, atlas, bone, p0, p1, dors_ax, bow_amt, 0, n_pts, radial_segs, ctx, profileFn, region);
}
fn addBowTube(mesh: *QuadMesh, frame_opt: ?BoneFrame, atlas_opt: ?*const LandmarkAtlas, bone: Bone, p0: Vec3, p1: Vec3, bow_ax: Vec3, bow_amt: f32, lat_hook: f32, n_pts: usize, radial_segs: usize, ctx: anytype, comptime profileFn: fn (@TypeOf(ctx), f32, f32) [2]f32, region: Region) !void {
    var buf: [24]Vec3 = undefined;
    const n = @min(n_pts, buf.len);
    for (0..n) |i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        var lp = lerpV(p0, p1, t).add(bow_ax.mul(bow_amt * @sin(t * std.math.pi)));
        if (lat_hook > 0.0) lp.x += lat_hook * @exp(-std.math.pow(f32, t / 0.18, 2.0));
        buf[i] = if (frame_opt) |fr| fr.toWorld(lp) else atlas_opt.?.pt(bone, lp);
    }
    const up_w = if (frame_opt != null) Vec3.init(0, 1, 0) else atlas_opt.?.pt(bone, p0.add(bow_ax.mul(0.01))).sub(atlas_opt.?.pt(bone, p0)).norm();
    try addSculptedTube(mesh, buf[0..n], up_w, radial_segs, ctx, profileFn, region);
}

pub const FrameAnchorSlot = struct { dst: *Vec3, lp: Vec3 };

pub fn applyFrameAnchors(frame: BoneFrame, items: []const FrameAnchorSlot) void {
    for (items) |it| it.dst.* = frame.toWorld(it.lp);
}

pub const AtlasAnchorSlot = struct { dst: *Vec3, bone: Bone, bind_pos: Vec3 };

pub fn applyAtlasAnchors(atlas: *const LandmarkAtlas, items: []const AtlasAnchorSlot) void {
    for (items) |it| it.dst.* = atlas.pt(it.bone, it.bind_pos);
}

pub fn writeFrameLine(out: []Vec3, frame: BoneFrame, p0: Vec3, p1: Vec3) void {
    if (out.len == 0) return;
    if (out.len == 1) {
        out[0] = frame.toWorld(p0);
        return;
    }
    for (out, 0..) |*dst, i| {
        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(out.len - 1));
        dst.* = frame.toWorld(lerpV(p0, p1, t));
    }
}

pub fn computeChordHermiteTangents(ctrl: []const Vec3, min_seg: f32, kt: []f32, tang: []Vec3) void {
    const n = ctrl.len;
    kt[0] = 0.0;
    var total_chord: f32 = 0.0;
    for (0..n - 1) |ci| {
        total_chord += @max(vecLen(ctrl[ci + 1].sub(ctrl[ci])), min_seg);
        kt[ci + 1] = total_chord;
    }
    for (1..n) |ci| kt[ci] /= total_chord;
    for (0..n) |ci| {
        const a = if (ci == 0) 0 else ci - 1;
        const b = if (ci + 1 == n) n - 1 else ci + 1;
        tang[ci] = ctrl[b].sub(ctrl[a]).mul(1.0 / @max(kt[b] - kt[a], 1e-4));
    }
}

pub fn sampleHermiteChain(ctrl: []const Vec3, kt: []const f32, tang: []const Vec3, out: []Vec3) void {
    const last = ctrl.len - 2;
    for (0..out.len) |si| {
        const t = @as(f32, @floatFromInt(si)) / @as(f32, @floatFromInt(out.len - 1));
        var seg: usize = 0;
        while (seg < last and t > kt[seg + 1]) : (seg += 1) {}
        const h_seg = @max(kt[seg + 1] - kt[seg], 1e-4);
        const u = clamp01((t - kt[seg]) / h_seg);
        const pa = ctrl[seg];
        const pb = ctrl[seg + 1];
        const ma = tang[seg].mul(h_seg);
        const mb = tang[seg + 1].mul(h_seg);
        out[si] = Vec3.init(hermite(pa.x, ma.x, pb.x, mb.x, u), hermite(pa.y, ma.y, pb.y, mb.y, u), hermite(pa.z, ma.z, pb.z, mb.z, u));
    }
}

pub fn SdfBoxSpec(comptime Ctx: type, comptime Xform: type) type {
    return struct { bmin: Vec3, bmax: Vec3, nx: usize, ny: usize, nz: usize, ctx: Ctx, xform_ctx: Xform, smooth_iters: usize = 2, flip_winding: bool = false, region: Region = .bone };
}

pub fn extractSdfBatch(gpa: std.mem.Allocator, out: *QuadMesh, items: anytype, comptime evalFn: anytype, comptime xformFn: anytype) !void {
    for (items) |it| try extractSdfMesh(gpa, out, it.bmin, it.bmax, it.nx, it.ny, it.nz, it.ctx, evalFn, it.xform_ctx, xformFn, it.smooth_iters, it.flip_winding, it.region);
}

test "bone shared primitives compile and validate frames" {
    std.testing.refAllDecls(@This());
    std.testing.refAllDecls(BoneFrame);
    std.testing.refAllDecls(AtlasXform);

    const Dummy = struct {
        fn eval(_: @This(), p: Vec3) f32 {
            return @sqrt(p.dot(p)) - 0.1;
        }
        fn xf(_: @This(), p: Vec3) Vec3 {
            return p;
        }
    };
    const Sp = SdfBoxSpec(Dummy, Dummy);
    const box: Sp = .{ .bmin = Vec3.init(-0.2, -0.2, -0.2), .bmax = Vec3.init(0.2, 0.2, 0.2), .nx = 4, .ny = 4, .nz = 4, .ctx = .{}, .xform_ctx = .{} };
    try std.testing.expectEqual(@as(usize, 4), box.nx);

    const pr = proxy("test", .{ Vec3{}, Vec3.init(0, 1, 0) }, .{ 0.01, 0.02 }, .{ 0.01, 0.02 }, Vec3.init(0, 0, 1));
    try std.testing.expectEqual(@as(u8, 2), pr.len);

    const mf = makeFrame(Vec3.init(0, 1, 0), Vec3.init(0, 0, 1));
    try std.testing.expectApproxEqAbs(@as(f32, 0.0), mf.ux.dot(mf.uy), 1e-5);
}
