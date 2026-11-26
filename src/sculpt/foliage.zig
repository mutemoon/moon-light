//! Crowns cut as clumps: each is the flat, folded summary of a bunch of twigs, not a leaf. Blunt heads, a notch or
//! two, every clump its own outline and the two halves of one clump never alike (docs/art.md 树).
//! A part lists sprays; each spray is rows of clumps laid like shingles down a cone or a dome, over a dark core.
const std = @import("std");
const s = @import("sdf.zig");
const sk = @import("../skeleton.zig");
const style = @import("../style.zig");
const V = s.V;
const v = s.v;

/// `r` reach, `h` fall from the apex to the hem, `n` clumps in the hem row, `cone` 1 = straight fir skirt, 0 = round head.
pub const Spray = struct { at: V, r: f32, h: f32, n: usize, rows: usize = 2, turn: f32 = 0, cone: f32 = 1, wide: f32 = 1 };

fn u8f(x: f32) u8 {
    return @intFromFloat(std.math.clamp(x, 0, 1) * 255);
}
/// `across` 0..1 over the clump and `along` 0 root .. 1 head ride in the free channels; the shader paints strokes with them.
fn vert(p: V, n: V, col: style.RGB, ao: f32, across: f32, along: f32) sk.Vertex {
    return .{
        .p = .{ p.x, p.y, p.z },
        .n = .{ n.x, n.y, n.z },
        .color = .{ u8f(col[0]), u8f(col[1]), u8f(col[2]), 0 },
        .mat = .{ u8f(0.03 + 0.94 * across), u8f(0.9), u8f(ao), u8f(along) }, // across > 0 marks a clump
        .bones = .{ 0, 0, @intFromEnum(style.Mat.leaf_hi), @intFromEnum(style.Family.leaf) },
        .weights = .{ 255, 0, 0, 0 },
    };
}
/// Half outlines as (along, across); the head is (1, offset). Fan, two notches, tongue, step: no two read alike.
const shapes = [_][5][2]f32{
    .{ .{ 0.22, 0.80 }, .{ 0.50, 1.00 }, .{ 0.72, 0.94 }, .{ 0.88, 0.70 }, .{ 0.97, 0.38 } },
    .{ .{ 0.28, 0.92 }, .{ 0.44, 0.56 }, .{ 0.62, 0.88 }, .{ 0.78, 0.50 }, .{ 0.95, 0.44 } },
    .{ .{ 0.30, 0.60 }, .{ 0.55, 0.74 }, .{ 0.78, 0.66 }, .{ 0.93, 0.48 }, .{ 0.99, 0.24 } },
    .{ .{ 0.16, 0.52 }, .{ 0.38, 0.98 }, .{ 0.50, 0.66 }, .{ 0.74, 0.86 }, .{ 0.92, 0.36 } },
    .{ .{ 0.24, 0.98 }, .{ 0.40, 1.04 }, .{ 0.58, 0.72 }, .{ 0.70, 0.78 }, .{ 0.90, 0.52 } },
};

/// The tree as one mass: an ellipsoid round every spray lights all clumps together; `lo`..`hi` carries the colour ramp.
const Crown = struct {
    c: V,
    r: V,
    lo: f32,
    hi: f32,
    fn normal(k: Crown, p: V) V {
        const q = p.sub(k.c);
        return v(q.x / (k.r.x * k.r.x), q.y / (k.r.y * k.r.y), q.z / (k.r.z * k.r.z)).norm();
    }
    /// Yellow-green at the top, the plain crown green below; the bottom fifth stays green.
    fn tint(k: Crown, y: f32) style.RGB {
        const t = std.math.clamp((y - k.lo) / (k.hi - k.lo), 0, 1);
        return style.mix(style.leaf_hi, style.leaf_top, t * t * (3 - 2 * t) * 0.85);
    }
};

const Clump = struct { a: V, b: V, dome: V, w: f32, fold: f32, left: usize, right: usize, head: f32 };

fn clump(gpa: std.mem.Allocator, verts: *std.ArrayList(sk.Vertex), idx: *std.ArrayList(u32), q: Clump, crown: Crown) !void {
    const along = q.b.sub(q.a);
    const side = along.cross(q.dome).norm();
    const up = side.cross(along).norm();
    const w = q.w;
    const tip = q.b.add(side.mul(w * q.head));
    for ([_]f32{ -1, 1 }) |sg| {
        const first: u32 = @intCast(verts.items.len);
        const flat = up.add(side.mul(sg * q.fold)).norm();
        const shape = shapes[if (sg > 0) q.right else q.left];
        var pts: [7]V = undefined;
        var uv: [7][2]f32 = undefined;
        pts[0] = q.a;
        uv[0] = .{ 0.5, 0 };
        for (shape, 0..) |k, i| {
            pts[i + 1] = q.a.add(along.mul(k[0])).add(side.mul(sg * w * k[1])).sub(up.mul(w * k[1] * q.fold * 0.7));
            uv[i + 1] = .{ 0.5 + sg * 0.5 * @min(k[1], 1), k[0] };
        }
        pts[6] = tip;
        uv[6] = .{ 0.5 + 0.5 * q.head, 1 };
        for (pts, uv, 0..) |p, t, i| {
            const n = crown.normal(p).mul(0.82).add(flat.mul(0.10)).add(q.dome.mul(0.08)).norm();
            // Inside the lit mass the head catches a touch more than the root: enough to keep the outline, never a new tone.
            const col = style.k(crown.tint(p.y), (if (sg > 0) @as(f32, 1.02) else 0.98) * (0.97 + 0.04 * t[1]));
            try verts.append(gpa, vert(p, n, col, if (i == 0) 0.80 else 0.92 + 0.08 * t[1], t[0], t[1]));
        }
        for (1..6) |i| try idx.appendSlice(gpa, &.{ first, first + @as(u32, @intCast(i)), first + @as(u32, @intCast(i)) + 1 });
    }
}

pub fn append(gpa: std.mem.Allocator, verts: *std.ArrayList(sk.Vertex), idx: *std.ArrayList(u32), sprays: []const Spray) !void {
    if (sprays.len == 0) return;
    var lo = v(9, 9, 9);
    var hi = v(-9, -9, -9);
    for (sprays) |sp| {
        lo = v(@min(lo.x, sp.at.x - sp.r), @min(lo.y, sp.at.y - sp.h), @min(lo.z, sp.at.z - sp.r));
        hi = v(@max(hi.x, sp.at.x + sp.r), @max(hi.y, sp.at.y), @max(hi.z, sp.at.z + sp.r));
    }
    const crown: Crown = .{
        .c = lo.add(hi).mul(0.5).sub(v(0, (hi.y - lo.y) * 0.12, 0)),
        .r = hi.sub(lo).mul(0.5).add(v(0.2, 0.2, 0.2)),
        .lo = lo.y + (hi.y - lo.y) * 0.18,
        .hi = hi.y,
    };
    const first = verts.items.len;
    for (sprays, 0..) |sp, si| for (0..sp.rows) |row| {
        const t1 = (@as(f32, @floatFromInt(row)) + 1) / @as(f32, @floatFromInt(sp.rows)); // hem of this row, 0 apex .. 1 rim
        const t0 = @max(0.04, t1 - 1.45 / @as(f32, @floatFromInt(sp.rows)));
        const n: usize = @max(4, @as(usize, @intFromFloat(@round(@as(f32, @floatFromInt(sp.n)) * (0.30 + 0.70 * t1)))));
        for (0..n) |i| {
            const salt: f32 = @floatFromInt(si * 31 + row * 7);
            const fi: f32 = @floatFromInt(i);
            const k = s.hash(fi, salt, 3);
            const k2 = s.hash(fi, salt, 11);
            const k3 = s.hash(fi, salt, 19);
            const ang = sp.turn + (fi + 0.5 * @as(f32, @floatFromInt(row % 2)) + (k - 0.5) * 0.7) / @as(f32, @floatFromInt(n)) * std.math.tau;
            const dir = v(@cos(ang), 0, @sin(ang));
            // Long and short, wide and narrow: the hand never cuts the same clump twice in a row.
            const stretch = 0.72 + 0.56 * k2 * k2;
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
            const w = std.math.pi * sp.r * @max(t1, 0.35) / @as(f32, @floatFromInt(n)) * (1.0 + 0.65 * k3) * sp.wide;
            const left: usize = @intFromFloat(k2 * 4.99);
            const right = (left + 1 + @as(usize, @intFromFloat(k3 * 3.99))) % shapes.len;
            // Lift the row off the core so its heads break the outline.
            const off = dome.mul(0.03 + 0.02 * k);
            try clump(gpa, verts, idx, .{ .a = a.add(off), .b = b.add(off), .dome = dome, .w = w, .fold = 0.30 + 0.24 * k, .left = left, .right = right, .head = (k3 - 0.5) * 0.5 }, crown);
        }
    };
    // Tiers read as tiers: whatever sits just under the hem of a higher spray is tucked, and the shader darkens its lit side.
    for (verts.items[first..]) |*vt| {
        const p = v(vt.p[0], vt.p[1], vt.p[2]);
        var tuck: f32 = 0;
        for (sprays) |sp| {
            if (sp.at.y < p.y + 0.05) continue;
            const dx = @sqrt((p.x - sp.at.x) * (p.x - sp.at.x) + (p.z - sp.at.z) * (p.z - sp.at.z));
            if (dx > sp.r * 1.35) continue;
            // Just past the hem the shade of the tier above still falls, fading out by a third of its reach.
            const hem = sp.at.y - sp.h * std.math.pow(f32, @min(dx / sp.r, 1), 1.1);
            const reach = s.smooth(sp.r * 1.35, sp.r * 0.95, dx);
            if (p.y < hem) tuck = @max(tuck, std.math.clamp(1 - (hem - p.y) / 0.8, 0, 1) * reach);
        }
        vt.mat[3] = u8f(@as(f32, @floatFromInt(vt.mat[3])) / 255 * (1 - 0.6 * tuck));
    }
}
