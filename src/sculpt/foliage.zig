//! Leaves cut as folded, barbed blades: hard points and hard creases that a polygonised field would melt away.
//! A part lists sprays; each spray is rows of blades laid like shingles down a cone or a dome, over a dark core.
const std = @import("std");
const s = @import("sdf.zig");
const sk = @import("../skeleton.zig");
const style = @import("../style.zig");
const V = s.V;
const v = s.v;

/// `r` reach, `h` fall from the apex to the hem, `n` blades in the hem row, `cone` 1 = straight fir skirt, 0 = round head.
pub const Spray = struct { at: V, r: f32, h: f32, n: usize, rows: usize = 2, turn: f32 = 0, cone: f32 = 1, wide: f32 = 1, tip: V = v(0, 0, 0) };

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

fn blade(gpa: std.mem.Allocator, verts: *std.ArrayList(sk.Vertex), idx: *std.ArrayList(u32), a: V, b: V, dome: V, w: f32, fold: f32, value: f32) !void {
    const along = b.sub(a);
    const side = along.cross(dome).norm();
    const up = side.cross(along).norm();
    for ([_]f32{ -1, 1 }) |sg| {
        const first: u32 = @intCast(verts.items.len);
        const flat = up.add(side.mul(sg * fold)).norm();
        const n = flat.mul(0.50).add(dome.mul(0.35)).add(v(0, 0.30, 0)).norm();
        // The two halves of the fold never share a value: that crease is the drawing.
        const col = style.k(style.leaf_hi, value * @as(f32, if (sg > 0) 1.42 else 0.92));
        try verts.append(gpa, vert(a, n, style.k(style.leaf_lo, value), 0.30));
        for (half) |k| try verts.append(gpa, vert(a.add(along.mul(k[0])).add(side.mul(sg * w * k[1])).sub(up.mul(w * k[1] * fold * 0.7)), n, col, 0.40 + 0.6 * k[0]));
        try verts.append(gpa, vert(b, n, style.mix(style.k(col, 1.15), style.blade, 0.40), 1.0));
        for (1..half.len + 1) |i| try idx.appendSlice(gpa, &.{ first, first + @as(u32, @intCast(i)), first + @as(u32, @intCast(i)) + 1 });
    }
}

pub fn append(gpa: std.mem.Allocator, verts: *std.ArrayList(sk.Vertex), idx: *std.ArrayList(u32), sprays: []const Spray) !void {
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
            const value = (0.84 + 0.26 * (1 - t1) + 0.16 * (k2 - 0.5)) * @as(f32, if (row % 2 == 0) 1.06 else 0.94);
            // Lift the row off the core so its points break the outline.
            const off = dome.mul(0.03 + 0.02 * k);
            try blade(gpa, verts, idx, a.add(off), b.add(off), dome, w, 0.42, value);
        }
    };
}
