//! Leaves cut as folded, barbed blades: hard points and hard creases that a polygonised field would melt away.
//! A part lists sprays; each spray is rows of blades laid like shingles down a cone or a dome, over a dark core.
const std = @import("std");
const s = @import("sdf.zig");
const sk = @import("../skeleton.zig");
const style = @import("../style.zig");
const V = s.V;
const v = s.v;

/// `r` reach, `h` fall from the apex to the hem, `n` blades in the hem row, `cone` 1 = straight fir skirt, 0 = round head.
pub const Spray = struct { red: bool = false, at: V, r: f32, h: f32, n: usize, rows: usize = 2, turn: f32 = 0, cone: f32 = 1, wide: f32 = 1, tip: V = v(0, 0, 0) };

fn u8f(x: f32) u8 {
    return @intFromFloat(std.math.clamp(x, 0, 1) * 255);
}
fn vert(p: V, n: V, col: style.RGB, ao: f32) sk.Vertex {
    return .{
        .p = .{ p.x, p.y, p.z },
        .n = .{ n.x, n.y, n.z },
        .color = .{ u8f(col[0]), u8f(col[1]), u8f(col[2]), 0 },
        .mat = .{ 0, u8f(0.9), u8f(ao), 128 },
        .bones = .{ 0, 0, @intFromEnum(style.Mat.leaf_hi), @intFromEnum(style.Family.leaf) },
        .weights = .{ 255, 0, 0, 0 },
    };
}
/// Outline of half a blade as (along, across): shoulder, notch, barb, notch; the tip is (1, 0).
const half = [_][2]f32{ .{ 0.30, 0.92 }, .{ 0.40, 0.56 }, .{ 0.64, 0.78 }, .{ 0.70, 0.34 } };

fn blade(gpa: std.mem.Allocator, verts: *std.ArrayList(sk.Vertex), idx: *std.ArrayList(u32), a: V, b: V, dome: V, crown: Crown, w: f32, fold: f32, leaf: style.RGB) !void {
    const along = b.sub(a);
    const side = along.cross(dome).norm();
    const up = side.cross(along).norm();
    for ([_]f32{ -1, 1 }) |sg| {
        const first: u32 = @intCast(verts.items.len);
        const flat = up.add(side.mul(sg * fold)).norm();
        // Light is worked out for the whole crown, not per blade: the blade only tips the crown normal a little.
        const col = style.k(leaf, if (sg > 0) 1.03 else 0.97);
        const pts = [_]V{a} ++ blk: {
            var o: [half.len]V = undefined;
            for (half, &o) |k, *q| q.* = a.add(along.mul(k[0])).add(side.mul(sg * w * k[1])).sub(up.mul(w * k[1] * fold * 0.7));
            break :blk o;
        } ++ [_]V{b};
        for (pts, 0..) |q, i| {
            const n = crown.normal(q).mul(0.82).add(flat.mul(0.10)).add(dome.mul(0.08)).norm();
            // Within the lit mass only, tips catch a touch more than roots: enough to keep the outline, never a new tone.
            const t: f32 = @as(f32, @floatFromInt(i)) / 5;
            try verts.append(gpa, vert(q, n, style.k(col, 0.90 + 0.16 * t), if (i == 0) 0.80 else 0.92 + 0.08 * t));
        }
        for (1..half.len + 1) |i| try idx.appendSlice(gpa, &.{ first, first + @as(u32, @intCast(i)), first + @as(u32, @intCast(i)) + 1 });
    }
}

/// The tree as one mass: an ellipsoid round every spray, whose normal lights all the blades together.
const Crown = struct {
    c: V,
    r: V,
    fn normal(k: Crown, p: V) V {
        const q = p.sub(k.c);
        return v(q.x / (k.r.x * k.r.x), q.y / (k.r.y * k.r.y), q.z / (k.r.z * k.r.z)).norm();
    }
};
pub fn append(gpa: std.mem.Allocator, verts: *std.ArrayList(sk.Vertex), idx: *std.ArrayList(u32), sprays: []const Spray) !void {
    if (sprays.len == 0) return;
    var lo = v(9, 9, 9);
    var hi = v(-9, -9, -9);
    for (sprays) |sp| {
        lo = v(@min(lo.x, sp.at.x - sp.r), @min(lo.y, sp.at.y - sp.h), @min(lo.z, sp.at.z - sp.r));
        hi = v(@max(hi.x, sp.at.x + sp.r), @max(hi.y, sp.at.y), @max(hi.z, sp.at.z + sp.r));
    }
    const crown: Crown = .{ .c = lo.add(hi).mul(0.5).sub(v(0, (hi.y - lo.y) * 0.12, 0)), .r = hi.sub(lo).mul(0.5).add(v(0.2, 0.2, 0.2)) };
    for (sprays, 0..) |sp, si| for (0..sp.rows) |row| {
        const t1 = (@as(f32, @floatFromInt(row)) + 1) / @as(f32, @floatFromInt(sp.rows)); // hem of this row, 0 apex .. 1 rim
        const t0 = @max(0.04, t1 - 1.45 / @as(f32, @floatFromInt(sp.rows)));
        const n: usize = @max(5, @as(usize, @intFromFloat(@round(@as(f32, @floatFromInt(sp.n)) * (0.30 + 0.70 * t1)))));
        for (0..n) |i| {
            const salt: f32 = @floatFromInt(si * 31 + row * 7);
            const k = s.hash(@floatFromInt(i), salt, 3);
            const k2 = s.hash(@floatFromInt(i), salt, 11);
            const ang = sp.turn + (@as(f32, @floatFromInt(i)) + 0.5 * @as(f32, @floatFromInt(row % 2)) + (k - 0.5) * 0.5) / @as(f32, @floatFromInt(n)) * std.math.tau;
            const dir = v(@cos(ang), 0, @sin(ang));
            const stretch = 0.84 + 0.36 * k2 * k2;
            const prof = struct {
                fn at(q: Spray, d: V, t: f32) V {
                    // Cone: straight fall with a flick at the hem. Dome: a quarter round that tucks under.
                    const c = q.at.add(d.mul(q.r * t)).add(v(0, -q.h * (0.15 * t + 0.85 * std.math.pow(f32, t, 1.25)), 0));
                    const th = t * 1.95;
                    const o = q.at.add(d.mul(q.r * @sin(@min(th, 1.75)))).add(v(0, -q.h * 0.62 * (1 - @cos(th)), 0));
                    return o.add(c.sub(o).mul(q.cone));
                }
            }.at;
            const a = prof(sp, dir, t0);
            var b = prof(sp, dir, t1);
            b = a.add(b.sub(a).mul(stretch)).add(v(0, 0.05 * (k - 0.3) * sp.h, 0)).add(dir.mul(0.06 * sp.r * t1));
            const dome = dir.mul(0.35 + 0.65 * t1 * (1 - 0.4 * sp.cone)).add(v(0, 1.0 - 0.75 * t1 * (1 - 0.5 * sp.cone), 0)).norm();
            const w = std.math.pi * sp.r * @max(t1, 0.35) / @as(f32, @floatFromInt(n)) * (1.15 + 0.35 * k) * sp.wide;
            const leaf = if (sp.red) style.maple else style.leaf_hi;
            // Lift the row off the core so its points break the outline.
            const off = dome.mul(0.03 + 0.02 * k);
            try blade(gpa, verts, idx, a.add(off), b.add(off), dome, crown, w, 0.42, leaf);
        }
    };
}
