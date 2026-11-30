//! Exact Catmull-Clark Subdivision Surface with semi-sharp creases and open-boundary preservation.
//! Turns clean anatomical quad cages into G2-smooth sculptural surfaces while preserving quad edge flow.
const std = @import("std");
const math = @import("ui_kit").math;
const qm = @import("quadmesh.zig");
const Vec3 = math.Vec3;
const Vertex = qm.Vertex;
const Quad = qm.Quad;
const QuadMesh = qm.QuadMesh;

const EdgeKey = struct { a: u32, b: u32 };
fn makeKey(u: u32, v: u32) EdgeKey {
    return if (u < v) .{ .a = u, .b = v } else .{ .a = v, .b = u };
}

const EdgeInfo = struct {
    f0: u32,
    f1: ?u32 = null,
    crease: f32 = 0,
    edge_vert: u32 = 0,
};

fn lerpVert(a: Vertex, b: Vertex, t: f32) Vertex {
    var r: Vertex = undefined;
    r.pos = a.pos.mul(1 - t).add(b.pos.mul(t));
    r.uv = .{ a.uv[0] * (1 - t) + b.uv[0] * t, a.uv[1] * (1 - t) + b.uv[1] * t };
    r.outline_w = a.outline_w * (1 - t) + b.outline_w * t;
    r.spec = a.spec * (1 - t) + b.spec * t;
    r.extra = a.extra * (1 - t) + b.extra * t;
    mergeWeights(&r, &.{ a, b }, &.{ 1 - t, t });
    return r;
}

fn avg4Vert(v0: Vertex, v1: Vertex, v2: Vertex, v3: Vertex) Vertex {
    var r: Vertex = undefined;
    r.pos = v0.pos.add(v1.pos).add(v2.pos).add(v3.pos).mul(0.25);
    r.uv = .{
        (v0.uv[0] + v1.uv[0] + v2.uv[0] + v3.uv[0]) * 0.25,
        (v0.uv[1] + v1.uv[1] + v2.uv[1] + v3.uv[1]) * 0.25,
    };
    r.outline_w = (v0.outline_w + v1.outline_w + v2.outline_w + v3.outline_w) * 0.25;
    r.spec = (v0.spec + v1.spec + v2.spec + v3.spec) * 0.25;
    r.extra = (v0.extra + v1.extra + v2.extra + v3.extra) * 0.25;
    mergeWeights(&r, &.{ v0, v1, v2, v3 }, &.{ 0.25, 0.25, 0.25, 0.25 });
    return r;
}

/// Blends skeletal bone weights from up to 4 source vertices and keeps the top 4 normalized influences.
fn mergeWeights(dst: *Vertex, srcs: []const Vertex, factors: []const f32) void {
    var acc_b: [16]u8 = undefined;
    var acc_w: [16]f32 = undefined;
    var n: usize = 0;
    for (srcs, factors) |sv, f| {
        for (0..4) |k| {
            const w = sv.weights[k] * f;
            if (w <= 1e-5) continue;
            const b = sv.bones[k];
            var found = false;
            for (0..n) |j| {
                if (acc_b[j] == b) {
                    acc_w[j] += w;
                    found = true;
                    break;
                }
            }
            if (!found and n < 16) {
                acc_b[n] = b;
                acc_w[n] = w;
                n += 1;
            }
        }
    }
    // Pick top 4 weights
    dst.bones = .{ 0, 0, 0, 0 };
    dst.weights = .{ 0, 0, 0, 0 };
    var total: f32 = 0;
    for (0..@min(n, 4)) |slot| {
        var best: usize = slot;
        for (slot + 1..n) |j| if (acc_w[j] > acc_w[best]) {
            best = j;
        };
        if (best != slot) {
            std.mem.swap(u8, &acc_b[slot], &acc_b[best]);
            std.mem.swap(f32, &acc_w[slot], &acc_w[best]);
        }
        dst.bones[slot] = acc_b[slot];
        dst.weights[slot] = acc_w[slot];
        total += acc_w[slot];
    }
    if (total > 1e-6) {
        for (&dst.weights) |*w| w.* /= total;
    } else {
        dst.weights[0] = 1;
    }
}

pub fn subdivideOnce(gpa: std.mem.Allocator, src: *const QuadMesh) !QuadMesh {
    const nv = src.verts.items.len;
    const nf = src.quads.items.len;

    var out = QuadMesh.init(gpa);
    errdefer out.deinit();

    // 1. Copy original vertex slots (updated in step 4)
    try out.verts.resize(gpa, nv + nf);

    // 2. Compute face points at indices [nv .. nv + nf)
    for (src.quads.items, 0..) |q, fi| {
        out.verts.items[nv + fi] = avg4Vert(
            src.verts.items[q.v[0]],
            src.verts.items[q.v[1]],
            src.verts.items[q.v[2]],
            src.verts.items[q.v[3]],
        );
    }

    // 3. Build undirected edge map and compute edge points
    var edges = std.AutoHashMap(EdgeKey, EdgeInfo).init(gpa);
    defer edges.deinit();
    try edges.ensureTotalCapacity(@intCast(nf * 2 + 16));

    for (src.quads.items, 0..) |q, fi| {
        for (0..4) |e| {
            const key = makeKey(q.v[e], q.v[(e + 1) % 4]);
            const gop = try edges.getOrPut(key);
            if (!gop.found_existing) {
                gop.value_ptr.* = .{ .f0 = @intCast(fi), .crease = q.crease[e] };
            } else {
                if (gop.value_ptr.f1 == null) gop.value_ptr.f1 = @intCast(fi);
                gop.value_ptr.crease = @max(gop.value_ptr.crease, q.crease[e]);
            }
        }
    }

    var eit = edges.iterator();
    while (eit.next()) |entry| {
        const k = entry.key_ptr.*;
        const info = entry.value_ptr;
        const va = src.verts.items[k.a];
        const vb = src.verts.items[k.b];
        var ev = lerpVert(va, vb, 0.5);
        if (info.f1) |f1| {
            const fp0 = out.verts.items[nv + info.f0].pos;
            const fp1 = out.verts.items[nv + f1].pos;
            const smooth_pos = va.pos.add(vb.pos).add(fp0).add(fp1).mul(0.25);
            const sharp_pos = ev.pos;
            const cr = std.math.clamp(info.crease, 0, 1);
            ev.pos = smooth_pos.mul(1 - cr).add(sharp_pos.mul(cr));
        }
        info.edge_vert = try out.addVert(ev);
    }

    // 4. Accumulate vertex updates (Catmull-Clark smooth / crease / boundary rules)
    const VAcc = struct {
        f_sum: Vec3 = .{},
        f_cnt: u32 = 0,
        r_sum: Vec3 = .{},
        e_cnt: u32 = 0,
        b_sum: Vec3 = .{},
        b_cnt: u32 = 0,
        c_sum: Vec3 = .{},
        c_cnt: u32 = 0,
        c_wt: f32 = 0,
    };
    const acc = try gpa.alloc(VAcc, nv);
    defer gpa.free(acc);
    @memset(acc, .{});

    for (src.quads.items, 0..) |q, fi| {
        const fp = out.verts.items[nv + fi].pos;
        for (q.v) |vi| {
            acc[vi].f_sum = acc[vi].f_sum.add(fp);
            acc[vi].f_cnt += 1;
        }
    }

    var eit2 = edges.iterator();
    while (eit2.next()) |entry| {
        const k = entry.key_ptr.*;
        const info = entry.value_ptr.*;
        const mid = src.verts.items[k.a].pos.add(src.verts.items[k.b].pos).mul(0.5);
        for ([2]u32{ k.a, k.b }) |vi| {
            const other = if (vi == k.a) k.b else k.a;
            acc[vi].r_sum = acc[vi].r_sum.add(mid);
            acc[vi].e_cnt += 1;
            if (info.f1 == null) {
                acc[vi].b_sum = acc[vi].b_sum.add(src.verts.items[other].pos);
                acc[vi].b_cnt += 1;
            } else if (info.crease > 0.01) {
                acc[vi].c_sum = acc[vi].c_sum.add(src.verts.items[other].pos);
                acc[vi].c_cnt += 1;
                acc[vi].c_wt += info.crease;
            }
        }
    }

    for (0..nv) |vi| {
        var v = src.verts.items[vi];
        const a = acc[vi];
        if (a.b_cnt == 2) {
            // Cubic B-spline boundary rule
            v.pos = v.pos.mul(0.75).add(a.b_sum.mul(0.125));
        } else if (a.b_cnt > 2) {
            // Corner stays sharp
        } else if (a.f_cnt >= 3 and a.e_cnt == a.f_cnt) {
            const n: f32 = @floatFromInt(a.f_cnt);
            const F = a.f_sum.mul(1.0 / n);
            const R = a.r_sum.mul(1.0 / n);
            const smooth_pos = F.add(R.mul(2.0)).add(v.pos.mul(n - 3.0)).mul(1.0 / n);
            if (a.c_cnt == 2) {
                const cr = std.math.clamp(a.c_wt * 0.5, 0, 1);
                const crease_pos = v.pos.mul(0.75).add(a.c_sum.mul(0.125));
                v.pos = smooth_pos.mul(1 - cr).add(crease_pos.mul(cr));
            } else if (a.c_cnt >= 3) {
                const cr = std.math.clamp(a.c_wt / @as(f32, @floatFromInt(a.c_cnt)), 0, 1);
                v.pos = smooth_pos.mul(1 - cr).add(v.pos.mul(cr));
            } else {
                v.pos = smooth_pos;
            }
        }
        out.verts.items[vi] = v;
    }

    // 5. Emit 4 sub-quads per original quad, preserving CCW winding & decaying creases softly
    try out.quads.ensureTotalCapacity(gpa, nf * 4);
    for (src.quads.items, 0..) |q, fi| {
        const f_idx: u32 = @intCast(nv + fi);
        var e_idx: [4]u32 = undefined;
        var e_cr: [4]f32 = undefined;
        for (0..4) |e| {
            const info = edges.get(makeKey(q.v[e], q.v[(e + 1) % 4])).?;
            e_idx[e] = info.edge_vert;
            e_cr[e] = @max(0, info.crease - 0.35);
        }
        for (0..4) |i| {
            const prev = (i + 3) % 4;
            out.quads.appendAssumeCapacity(.{
                .v = .{ q.v[i], e_idx[i], f_idx, e_idx[prev] },
                .crease = .{ e_cr[i], 0, 0, e_cr[prev] },
                .region = q.region,
            });
        }
    }
    return out;
}

pub fn subdivide(gpa: std.mem.Allocator, src: *const QuadMesh, levels: u32) !QuadMesh {
    var cur = QuadMesh.init(gpa);
    try cur.verts.appendSlice(gpa, src.verts.items);
    try cur.quads.appendSlice(gpa, src.quads.items);
    for (0..levels) |_| {
        const next = try subdivideOnce(gpa, &cur);
        cur.deinit();
        cur = next;
    }
    return cur;
}
