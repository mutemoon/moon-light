//! Pure-Zig Parametric Osteology Sculpting Engine (`bone_sculpt.zig`):
//! Provides museum-grade procedural 3D bone generation primitives with ZERO external meshes:
//!   1) Full analytical 3D SDF primitive & smooth-CSG library (ellipsoids, exact round-cones,
//!      toroidal rings for sockets/foramina, oriented boxes, smooth union/subtraction/intersection).
//!   2) Fast Pure-Quad Naive Surface Nets extractor (`extractSdfMesh`) with exact outward CCW winding,
//!      Newton zero-level projection, volume-preserving Taubin fairing, and 4-tap volumetric SDF Ambient Occlusion!
//!   3) High-resolution custom cross-section parametric tube lofter (`addSculptedTube`) with dome end caps
//!      (ideal for slender curved ribs, fibula, clavicles, metacarpals, metatarsals, and phalanges).
const std = @import("std");
const math = @import("ui_kit").math;
const spec = @import("../../core/spec.zig");
const qm = @import("../../core/quadmesh.zig");
const jobs = @import("../../core/jobs.zig");
const sys = @import("../system.zig");
pub const Vec3 = math.Vec3;
pub const QuadMesh = qm.QuadMesh;
pub const Vertex = qm.Vertex;
pub const Region = spec.Region;

// =============================================================================
// 1. ANALYTICAL 3D SDF PRIMITIVES & SMOOTH CSG OPERATORS
// =============================================================================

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

/// Smooth CSG subtraction: carves `b` out of `a` with fillet radius `k` (sockets, fossae, foramina, notches!).
pub inline fn sdSub(a: f32, b: f32, k: f32) f32 {
    return smax(a, -b, k);
}

pub inline fn sdSphere(p: Vec3, c: Vec3, r: f32) f32 {
    const d = p.sub(c);
    return @sqrt(d.dot(d)) - r;
}

/// Anisotropic axis-aligned ellipsoid (exact on principal axes, C1 smooth everywhere).
pub inline fn sdEllipsoid(p: Vec3, c: Vec3, rad: Vec3) f32 {
    const q = p.sub(c);
    const rx = @max(rad.x, 1e-4);
    const ry = @max(rad.y, 1e-4);
    const rz = @max(rad.z, 1e-4);
    const qx = q.x / rx;
    const qy = q.y / ry;
    const qz = q.z / rz;
    const k0 = @sqrt(qx * qx + qy * qy + qz * qz);
    if (k0 < 1e-5) return -@min(rx, @min(ry, rz));
    const k1 = @sqrt((q.x / (rx * rx)) * (q.x / (rx * rx)) + (q.y / (ry * ry)) * (q.y / (ry * ry)) + (q.z / (rz * rz)) * (q.z / (rz * rz)));
    return k0 * (k0 - 1.0) / @max(k1, 1e-6);
}

/// Arbitrarily oriented ellipsoid defined by orthonormal frame `(ux, uy, uz)` and radii `rad`.
pub inline fn sdEllipsoidFrame(p: Vec3, c: Vec3, ux: Vec3, uy: Vec3, uz: Vec3, rad: Vec3) f32 {
    const d = p.sub(c);
    const lp = Vec3.init(d.dot(ux), d.dot(uy), d.dot(uz));
    return sdEllipsoid(lp, Vec3{}, rad);
}

/// Exact capsule between `a` and `b` with constant radius `r`.
pub inline fn sdCapsule(p: Vec3, a: Vec3, b: Vec3, r: f32) f32 {
    const pa = p.sub(a);
    const ba = b.sub(a);
    const ba2 = ba.dot(ba);
    const h = if (ba2 > 1e-10) std.math.clamp(pa.dot(ba) / ba2, 0.0, 1.0) else 0.0;
    const d = pa.sub(ba.mul(h));
    return @sqrt(d.dot(d)) - r;
}

/// Exact Inigo Quilez `sdRoundCone`: smooth tapered capsule from `(a, ra)` to `(b, rb)` with ZERO step artifacts!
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

/// Anisotropic flat/elliptical capsule segment (great for flat bone plates, iliac blades, zygomatic arches, scapular spine!).
pub inline fn sdFlatCapsule(p: Vec3, a: Vec3, b: Vec3, flat_axis: Vec3, r_wide_a: f32, r_wide_b: f32, r_thin_a: f32, r_thin_b: f32) f32 {
    const ab = b.sub(a);
    const ab2 = ab.dot(ab);
    const t = if (ab2 > 1e-10) std.math.clamp(p.sub(a).dot(ab) / ab2, 0.0, 1.0) else 0.0;
    const closest = a.add(ab.mul(t));
    const rel = p.sub(closest);
    const tan = if (ab2 > 1e-10) ab.mul(1.0 / @sqrt(ab2)) else Vec3.init(0, 1, 0);
    var v_ax = flat_axis.sub(tan.mul(flat_axis.dot(tan)));
    if (v_ax.dot(v_ax) < 1e-6) {
        const alt = if (@abs(tan.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(1, 0, 0);
        v_ax = alt.sub(tan.mul(alt.dot(tan)));
    }
    v_ax = v_ax.norm();
    const u_ax = v_ax.cross(tan).norm();
    const ru = @max(r_wide_a + (r_wide_b - r_wide_a) * t, 0.001);
    const rv = @max(r_thin_a + (r_thin_b - r_thin_a) * t, 0.001);
    const du = rel.dot(u_ax);
    const dv = rel.dot(v_ax);
    const dt = rel.dot(tan);
    const r_avg = @min(ru, rv);
    const k0 = @sqrt((du / ru) * (du / ru) + (dv / rv) * (dv / rv) + (dt / r_avg) * (dt / r_avg));
    if (k0 < 1e-5) return -r_avg;
    const k1 = @sqrt((du / (ru * ru)) * (du / (ru * ru)) + (dv / (rv * rv)) * (dv / (rv * rv)) + (dt / (r_avg * r_avg)) * (dt / (r_avg * r_avg)));
    return k0 * (k0 - 1.0) / @max(k1, 1e-6);
}

/// Rounded axis-aligned box.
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

/// Oriented rounded box defined by orthonormal axes `(ux, uy, uz)`.
pub inline fn sdBoxFrame(p: Vec3, c: Vec3, ux: Vec3, uy: Vec3, uz: Vec3, half: Vec3, r: f32) f32 {
    const d = p.sub(c);
    const lp = Vec3.init(d.dot(ux), d.dot(uy), d.dot(uz));
    return sdRoundBox(lp, Vec3{}, half, r);
}

/// Oriented torus centered at `c` with ring normal `axis`, major radius `R`, tube radius `r`.
/// Ideal for orbital rims, acetabulum lunate rim, obturator ring, vertebral neural arch!
pub inline fn sdTorus(p: Vec3, c: Vec3, axis: Vec3, major_r: f32, minor_r: f32) f32 {
    const d = p.sub(c);
    const ax = axis.norm();
    const h = d.dot(ax);
    const radial_v = d.sub(ax.mul(h));
    const radial_len = @sqrt(radial_v.dot(radial_v));
    const qx = radial_len - major_r;
    return @sqrt(qx * qx + h * h) - minor_r;
}

/// Distance to a thick rounded triangle plate `(a, b, c)` with thickness `half_thick`!
/// SUPER useful for curved scapular blade, iliac wing, sternum plate, and sacrum!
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
    // All three signs agree (either all +1 or all -1 -> |sum| == 3) when point projects INSIDE triangle!
    if (s0 + s1 + s2 != 3 and s0 + s1 + s2 != -3) {
        const e0 = ba.mul(std.math.clamp(ba.dot(pa) / @max(ba.dot(ba), 1e-10), 0.0, 1.0)).sub(pa);
        const e1 = cb.mul(std.math.clamp(cb.dot(pb) / @max(cb.dot(cb), 1e-10), 0.0, 1.0)).sub(pb);
        const e2 = ac.mul(std.math.clamp(ac.dot(pc) / @max(ac.dot(ac), 1e-10), 0.0, 1.0)).sub(pc);
        d2 = @min(e0.dot(e0), @min(e1.dot(e1), e2.dot(e2)));
    } else {
        const dn = nor.dot(pa);
        d2 = dn * dn / nor2;
    }
    return @sqrt(d2) - half_thick;
}

/// Smooth half-space plane: negative on `-normal` side, positive on `+normal` side.
pub inline fn sdPlane(p: Vec3, pt: Vec3, normal: Vec3) f32 {
    return p.sub(pt).dot(normal.norm());
}

/// Helper: build an orthonormal frame `(ux, uy, uz)` from a primary direction `dir` and hint `up_hint`.
pub fn makeFrame(dir: Vec3, up_hint: Vec3) struct { ux: Vec3, uy: Vec3, uz: Vec3 } {
    const uy = if (dir.dot(dir) > 1e-10) dir.norm() else Vec3.init(0, 1, 0);
    var uz = up_hint.sub(uy.mul(up_hint.dot(uy)));
    if (uz.dot(uz) < 1e-6) {
        const alt = if (@abs(uy.z) < 0.9) Vec3.init(0, 0, 1) else Vec3.init(1, 0, 0);
        uz = alt.sub(uy.mul(alt.dot(uy)));
    }
    uz = uz.norm();
    const ux = uy.cross(uz).norm();
    return .{ .ux = ux, .uy = uy, .uz = uz };
}

// =============================================================================
// 2. PURE-QUAD NAIVE SURFACE NETS SDF EXTRACTOR WITH VOLUMETRIC SDF AO
// =============================================================================

fn sdfGrad(ctx: anytype, comptime evalFn: fn (@TypeOf(ctx), Vec3) f32, p: Vec3, eps: f32) Vec3 {
    const dx = evalFn(ctx, Vec3.init(p.x + eps, p.y, p.z)) - evalFn(ctx, Vec3.init(p.x - eps, p.y, p.z));
    const dy = evalFn(ctx, Vec3.init(p.x, p.y + eps, p.z)) - evalFn(ctx, Vec3.init(p.x, p.y - eps, p.z));
    const dz = evalFn(ctx, Vec3.init(p.x, p.y, p.z + eps)) - evalFn(ctx, Vec3.init(p.x, p.y, p.z - eps));
    const g = Vec3.init(dx, dy, dz);
    return if (g.dot(g) > 1e-14) g.norm() else Vec3.init(0, 1, 0);
}

fn sdfVolumetricAO(ctx: anytype, comptime evalFn: fn (@TypeOf(ctx), Vec3) f32, p: Vec3, n: Vec3, base_r: f32) f32 {
    const radii = [4]f32{ base_r * 1.0, base_r * 2.4, base_r * 5.0, base_r * 9.5 };
    const weights = [4]f32{ 0.34, 0.28, 0.22, 0.16 };
    var occ: f32 = 0.0;
    for (radii, weights) |r, w| {
        const d = evalFn(ctx, p.add(n.mul(r)));
        occ += w * std.math.clamp((r - d) / r, 0.0, 1.0);
    }
    return std.math.clamp(1.0 - occ * 0.78, 0.24, 1.0);
}

/// Extracts a watertight, organic pure-quad mesh from ANY parametric 3D SDF inside `[bmin, bmax]`.
/// - `evalFn(ctx, p) < 0` is INSIDE the bone; `>= 0` is OUTSIDE.
/// - `xformFn(xform_ctx, p_local)` maps local bone space -> posed world space (e.g. `atlas.pt(.head, p)`).
/// - Set `flip_winding = true` ONLY if `xformFn` performs an odd mirror reflection (det < 0).
/// - Stores true 4-tap volumetric SDF Ambient Occlusion in `Vertex.extra` (read automatically by `compiler.zig`!).
pub fn extractSdfMesh(
    gpa: std.mem.Allocator,
    out: *QuadMesh,
    bmin: Vec3,
    bmax: Vec3,
    nx: usize,
    ny: usize,
    nz: usize,
    ctx: anytype,
    comptime evalFn: fn (@TypeOf(ctx), Vec3) f32,
    xform_ctx: anytype,
    comptime xformFn: fn (@TypeOf(xform_ctx), Vec3) Vec3,
    smooth_iters: usize,
    flip_winding: bool,
    region: Region,
) !void {
    const gx = nx + 1;
    const gy = ny + 1;
    const gz = nz + 1;
    const dx = (bmax.x - bmin.x) / @as(f32, @floatFromInt(nx));
    const dy = (bmax.y - bmin.y) / @as(f32, @floatFromInt(ny));
    const dz = (bmax.z - bmin.z) / @as(f32, @floatFromInt(nz));
    const h_min = @min(dx, @min(dy, dz));

    // 1. Sample 3D SDF grid in parallel across Z slices (100% deterministic!)
    const vals = try gpa.alloc(f32, gx * gy * gz);
    defer gpa.free(vals);
    {
        const SampleCtx = struct {
            vals: []f32,
            bmin: Vec3,
            dx: f32,
            dy: f32,
            dz: f32,
            gx: usize,
            gy: usize,
            ctx: @TypeOf(ctx),
        };
        var sctx: SampleCtx = .{ .vals = vals, .bmin = bmin, .dx = dx, .dy = dy, .dz = dz, .gx = gx, .gy = gy, .ctx = ctx };
        const sampleWork = struct {
            fn run(c: *SampleCtx, z0: usize, z1: usize) void {
                for (z0..z1) |iz| {
                    const pz = c.bmin.z + @as(f32, @floatFromInt(iz)) * c.dz;
                    for (0..c.gy) |iy| {
                        const py = c.bmin.y + @as(f32, @floatFromInt(iy)) * c.dy;
                        const row_off = (iz * c.gy + iy) * c.gx;
                        for (0..c.gx) |ix| {
                            const px = c.bmin.x + @as(f32, @floatFromInt(ix)) * c.dx;
                            c.vals[row_off + ix] = evalFn(c.ctx, Vec3.init(px, py, pz));
                        }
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

    const edges = [12][2]u8{
        .{ 0, 1 }, .{ 2, 3 }, .{ 4, 5 }, .{ 6, 7 }, // X edges
        .{ 0, 2 }, .{ 1, 3 }, .{ 4, 6 }, .{ 5, 7 }, // Y edges
        .{ 0, 4 }, .{ 1, 5 }, .{ 2, 6 }, .{ 3, 7 }, // Z edges
    };
    const corner_off = [8][3]f32{
        .{ 0, 0, 0 }, .{ 1, 0, 0 }, .{ 0, 1, 0 }, .{ 1, 1, 0 },
        .{ 0, 0, 1 }, .{ 1, 0, 1 }, .{ 0, 1, 1 }, .{ 1, 1, 1 },
    };

    // 2. Place one Surface Nets vertex per sign-changing cell (deterministic order), then Newton-project in parallel!
    for (0..nz) |cz| {
        for (0..ny) |cy| {
            for (0..nx) |cx| {
                var cv: [8]f32 = undefined;
                var mask: u8 = 0;
                for (0..8) |ci| {
                    const ix = cx + (ci & 1);
                    const iy = cy + ((ci >> 1) & 1);
                    const iz = cz + ((ci >> 2) & 1);
                    const v = vals[(iz * gy + iy) * gx + ix];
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
                    sum.x += ca[0] + (cb[0] - ca[0]) * t;
                    sum.y += ca[1] + (cb[1] - ca[1]) * t;
                    sum.z += ca[2] + (cb[2] - ca[2]) * t;
                    cnt += 1.0;
                }
                const inv_c = 1.0 / @max(cnt, 1.0);
                const p = Vec3.init(
                    bmin.x + (@as(f32, @floatFromInt(cx)) + sum.x * inv_c) * dx,
                    bmin.y + (@as(f32, @floatFromInt(cy)) + sum.y * inv_c) * dy,
                    bmin.z + (@as(f32, @floatFromInt(cz)) + sum.z * inv_c) * dz,
                );
                cell_vid[(cz * ny + cy) * nx + cx] = @intCast(local_pts.items.len);
                try local_pts.append(gpa, p);
            }
        }
    }

    const n_local = local_pts.items.len;
    if (n_local == 0) return;

    // 2B. Parallel exact Newton projection onto zero isosurface!
    {
        const ProjCtx = struct { pts: []Vec3, ctx: @TypeOf(ctx), eps: f32, clamp_r: f32 };
        var pctx: ProjCtx = .{ .pts = local_pts.items, .ctx = ctx, .eps = h_min * 0.45, .clamp_r = h_min * 0.45 };
        const projWork = struct {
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
        jobs.parallelFor(n_local, 64, ProjCtx, &pctx, projWork);
    }

    // 3. Emit exact outward CCW pure quads for every sign-changing interior grid edge
    var local_quads: std.ArrayList([4]u32) = .empty;
    defer local_quads.deinit(gpa);

    const pushQuad = struct {
        fn run(al: *std.ArrayList([4]u32), g_alloc: std.mem.Allocator, q: [4]u32, rev: bool) !void {
            if (q[0] == NONE or q[1] == NONE or q[2] == NONE or q[3] == NONE) return;
            try al.append(g_alloc, if (rev) .{ q[0], q[3], q[2], q[1] } else q);
        }
    }.run;

    // X-edges: (ix, iy, iz) -> (ix+1, iy, iz), iy in 1..ny, iz in 1..nz
    for (1..nz) |iz| {
        for (1..ny) |iy| {
            for (0..nx) |ix| {
                const v0 = vals[(iz * gy + iy) * gx + ix];
                const v1 = vals[(iz * gy + iy) * gx + ix + 1];
                if ((v0 < 0.0) == (v1 < 0.0)) continue;
                const c0 = cell_vid[((iz - 1) * ny + (iy - 1)) * nx + ix];
                const c1 = cell_vid[((iz - 1) * ny + iy) * nx + ix];
                const c2 = cell_vid[(iz * ny + iy) * nx + ix];
                const c3 = cell_vid[(iz * ny + (iy - 1)) * nx + ix];
                const neg_x = (v0 >= 0.0);
                try pushQuad(&local_quads, gpa, .{ c0, c1, c2, c3 }, neg_x != flip_winding);
            }
        }
    }
    // Y-edges: (ix, iy, iz) -> (ix, iy+1, iz), ix in 1..nx, iz in 1..nz
    for (1..nz) |iz| {
        for (0..ny) |iy| {
            for (1..nx) |ix| {
                const v0 = vals[(iz * gy + iy) * gx + ix];
                const v1 = vals[(iz * gy + (iy + 1)) * gx + ix];
                if ((v0 < 0.0) == (v1 < 0.0)) continue;
                const c0 = cell_vid[((iz - 1) * ny + iy) * nx + (ix - 1)];
                const c1 = cell_vid[(iz * ny + iy) * nx + (ix - 1)];
                const c2 = cell_vid[(iz * ny + iy) * nx + ix];
                const c3 = cell_vid[((iz - 1) * ny + iy) * nx + ix];
                const neg_y = (v0 >= 0.0);
                try pushQuad(&local_quads, gpa, .{ c0, c1, c2, c3 }, neg_y != flip_winding);
            }
        }
    }
    // Z-edges: (ix, iy, iz) -> (ix, iy, iz+1), ix in 1..nx, iy in 1..ny
    for (0..nz) |iz| {
        for (1..ny) |iy| {
            for (1..nx) |ix| {
                const v0 = vals[(iz * gy + iy) * gx + ix];
                const v1 = vals[((iz + 1) * gy + iy) * gx + ix];
                if ((v0 < 0.0) == (v1 < 0.0)) continue;
                const c0 = cell_vid[(iz * ny + (iy - 1)) * nx + (ix - 1)];
                const c1 = cell_vid[(iz * ny + (iy - 1)) * nx + ix];
                const c2 = cell_vid[(iz * ny + iy) * nx + ix];
                const c3 = cell_vid[(iz * ny + iy) * nx + (ix - 1)];
                const neg_z = (v0 >= 0.0);
                try pushQuad(&local_quads, gpa, .{ c0, c1, c2, c3 }, neg_z != flip_winding);
            }
        }
    }

    if (local_quads.items.len == 0) return;

    // 4. Volume-Preserving Taubin Fairing + Exact SDF Surface Re-Projection (eliminates 100% of voxel staircasing!)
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
                    if (nbr_cnt[i] > 0.5) {
                        const avg = nbr_sum[i].mul(1.0 / nbr_cnt[i]);
                        local_pts.items[i] = local_pts.items[i].add(avg.sub(local_pts.items[i]).mul(fac));
                    }
                }
            }
            // Snap gently back onto exact zero level-set in parallel so thin ridges & sharp sockets never wash out!
            const ReprojCtx = struct { pts: []Vec3, ctx: @TypeOf(ctx), eps: f32, clamp_r: f32 };
            var rctx: ReprojCtx = .{ .pts = local_pts.items, .ctx = ctx, .eps = h_min * 0.45, .clamp_r = h_min * 0.50 };
            const reprojWork = struct {
                fn run(c: *ReprojCtx, s: usize, e: usize) void {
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
            jobs.parallelFor(n_local, 64, ReprojCtx, &rctx, reprojWork);
        }
    }

    // 5. Parallel 4-tap volumetric SDF AO + transform into posed world space!
    const base_v: u32 = @intCast(out.verts.items.len);
    try out.verts.resize(gpa, base_v + n_local);
    try out.quads.ensureUnusedCapacity(gpa, local_quads.items.len);

    const ao_base_r = @max(h_min * 1.15, 0.0028);
    {
        const EmitCtx = struct {
            pts: []const Vec3,
            dst: []Vertex,
            ctx: @TypeOf(ctx),
            xform_ctx: @TypeOf(xform_ctx),
            eps: f32,
            ao_base_r: f32,
        };
        var ectx: EmitCtx = .{
            .pts = local_pts.items,
            .dst = out.verts.items[base_v .. base_v + n_local],
            .ctx = ctx,
            .xform_ctx = xform_ctx,
            .eps = h_min * 0.5,
            .ao_base_r = ao_base_r,
        };
        const emitWork = struct {
            fn run(c: *EmitCtx, s: usize, e: usize) void {
                for (s..e) |i| {
                    const lp = c.pts[i];
                    const n = sdfGrad(c.ctx, evalFn, lp, c.eps);
                    const ao = sdfVolumetricAO(c.ctx, evalFn, lp, n, c.ao_base_r);
                    const wp = xformFn(c.xform_ctx, lp);
                    c.dst[i] = .{
                        .pos = wp,
                        .uv = .{ 0.5, 0.5 },
                        .outline_w = 0.0009,
                        .spec = 0.32,
                        .extra = ao,
                    };
                }
            }
        }.run;
        jobs.parallelFor(n_local, 64, EmitCtx, &ectx, emitWork);
    }
    for (local_quads.items) |q| {
        out.quads.appendAssumeCapacity(.{
            .v = .{ base_v + q[0], base_v + q[1], base_v + q[2], base_v + q[3] },
            .region = region,
        });
    }
}

// =============================================================================
// 3. HIGH-RES PARAMETRIC CROSS-SECTION TUBE LOFTER (RIBS, CLAVICLE, PHALANGES!)
// =============================================================================

/// Builds a closed, smooth, dome-capped pure-quad parametric bone tube along `pts[0..n_pts]`
/// using a custom anatomical cross-section profile `profileFn(ctx, t, theta) -> [2]f32` (returns `(u_offset, v_offset)`).
/// Ideal for thin curved ribs with costal grooves, triangular-prism tibiae, clavicles, and articulated phalanges!
pub fn addSculptedTube(
    out: *QuadMesh,
    pts: []const Vec3,
    up_hint: Vec3,
    radial_segs: usize,
    ctx: anytype,
    comptime profileFn: fn (@TypeOf(ctx), f32, f32) [2]f32,
    region: Region,
) !void {
    std.debug.assert(pts.len >= 2 and radial_segs >= 6 and radial_segs <= 24 and (radial_segs % 2 == 0));
    const n = pts.len;
    const nr = radial_segs;

    // Parallel-transport frame along curve (twist-free!)
    var rings = try out.gpa.alloc([24]u32, n + 2); // +2 rounded dome end rings for smooth epiphyses!
    defer out.gpa.free(rings);

    var prev_v = Vec3{};
    var first_u = Vec3{};
    var first_v = Vec3{};
    var first_tan = Vec3{};
    var last_u = Vec3{};
    var last_v = Vec3{};
    var last_tan = Vec3{};

    for (0..n) |i| {
        const tan = if (i == 0)
            pts[1].sub(pts[0]).norm()
        else if (i == n - 1)
            pts[i].sub(pts[i - 1]).norm()
        else
            pts[i + 1].sub(pts[i - 1]).norm();

        var v_ax = if (i == 0)
            up_hint.sub(tan.mul(up_hint.dot(tan)))
        else
            prev_v.sub(tan.mul(prev_v.dot(tan)));
        if (v_ax.dot(v_ax) < 1e-6) {
            const alt = if (@abs(tan.y) < 0.9) Vec3.init(0, 1, 0) else Vec3.init(1, 0, 0);
            v_ax = alt.sub(tan.mul(alt.dot(tan)));
        }
        v_ax = v_ax.norm();
        prev_v = v_ax;
        const u_ax = v_ax.cross(tan).norm();
        if (i == 0) {
            first_u = u_ax;
            first_v = v_ax;
            first_tan = tan;
        }
        if (i == n - 1) {
            last_u = u_ax;
            last_v = v_ax;
            last_tan = tan;
        }

        const t = @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(n - 1));
        for (0..nr) |k| {
            const theta = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, @floatFromInt(nr)));
            const uv_off = profileFn(ctx, t, theta);
            const p = pts[i].add(u_ax.mul(uv_off[0])).add(v_ax.mul(uv_off[1]));
            rings[i + 1][k] = try out.addVert(.{
                .pos = p,
                .uv = .{ @as(f32, @floatFromInt(k)) / @as(f32, @floatFromInt(nr)), t },
                .outline_w = 0.0009,
                .spec = 0.34,
                .extra = 0.0,
            });
        }
    }

    // Smooth dome shoulder ring at start (rings[0]) and end (rings[n+1]) so ends are organic rounded bone heads!
    var avg_r0: f32 = 0;
    var avg_r1: f32 = 0;
    for (0..nr) |k| {
        const theta = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, @floatFromInt(nr)));
        const p0 = profileFn(ctx, 0.0, theta);
        const p1 = profileFn(ctx, 1.0, theta);
        avg_r0 += @sqrt(p0[0] * p0[0] + p0[1] * p0[1]);
        avg_r1 += @sqrt(p1[0] * p1[0] + p1[1] * p1[1]);
    }
    avg_r0 /= @as(f32, @floatFromInt(nr));
    avg_r1 /= @as(f32, @floatFromInt(nr));

    const cap0_shift = first_tan.mul(-avg_r0 * 0.55);
    const cap1_shift = last_tan.mul(avg_r1 * 0.55);
    for (0..nr) |k| {
        const theta = @as(f32, @floatFromInt(k)) * (std.math.tau / @as(f32, @floatFromInt(nr)));
        const p0 = profileFn(ctx, 0.0, theta);
        const p1 = profileFn(ctx, 1.0, theta);
        rings[0][k] = try out.addVert(.{
            .pos = pts[0].add(cap0_shift).add(first_u.mul(p0[0] * 0.58)).add(first_v.mul(p0[1] * 0.58)),
            .uv = .{ 0.5, 0.0 },
            .outline_w = 0.0008,
            .spec = 0.34,
        });
        rings[n + 1][k] = try out.addVert(.{
            .pos = pts[n - 1].add(cap1_shift).add(last_u.mul(p1[0] * 0.58)).add(last_v.mul(p1[1] * 0.58)),
            .uv = .{ 0.5, 1.0 },
            .outline_w = 0.0008,
            .spec = 0.34,
        });
    }

    for (0..n + 1) |i| {
        try out.bridgeClosed(rings[i][0..nr], rings[i + 1][0..nr], region);
    }

    const c0 = try out.addVert(.{ .pos = pts[0].add(first_tan.mul(-avg_r0 * 0.80)), .uv = .{ 0.5, 0 }, .outline_w = 0.0007 });
    const c1 = try out.addVert(.{ .pos = pts[n - 1].add(last_tan.mul(avg_r1 * 0.80)), .uv = .{ 0.5, 1 }, .outline_w = 0.0007 });
    var k: usize = 0;
    while (k + 1 < nr) : (k += 2) {
        const k2 = (k + 2) % nr;
        _ = try out.addQuad(.{ .v = .{ c0, rings[0][k2], rings[0][k + 1], rings[0][k] }, .region = region });
        _ = try out.addQuad(.{ .v = .{ c1, rings[n + 1][k], rings[n + 1][k + 1], rings[n + 1][k2] }, .region = region });
    }
}

/// Adds an invisible bone collision proxy into `AnatomyScene` so L5 skin wrap & bone_prox stay exact & blazing fast!
pub fn addBoneProxy(
    scene: *sys.AnatomyScene,
    name: []const u8,
    pts_in: []const Vec3,
    ru_in: []const f32,
    rv_in: []const f32,
    up_hint: Vec3,
) !void {
    const n = @min(pts_in.len, sys.MAX_STATIONS);
    var st: sys.AnatStrand = .{
        .name = name,
        .layer = .bone,
        .n_pts = n,
        .pts = undefined,
        .ru = undefined,
        .rv = undefined,
        .up_hint = up_hint,
        .radial_segs = 6,
        .skin_blend = 0.005,
        .supports_skin = true,
        .visible = false,
    };
    for (0..n) |i| {
        st.pts[i] = pts_in[i];
        st.ru[i] = ru_in[i];
        st.rv[i] = rv_in[i];
    }
    try scene.addStrand(st);
}
