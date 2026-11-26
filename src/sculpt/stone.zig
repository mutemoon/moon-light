//! Loose rock for dressing walls: few planes, fat rounded edges, one mass that dominates (docs/art.md 地图).
const s = @import("sdf.zig");
const style = @import("../style.zig");
const H = @import("anatomy.zig");
const Part = H.Part;
const V = s.V;
const S = s.S;
const v = s.v;
const smax = s.smax;
fn c(x: style.Mat) u8 {
    return @intFromEnum(x);
}
/// A block cut by tilted planes, then rounded. `lean` tips the top, `r` fattens the edges.
fn block(p: V, at: V, half: V, yaw: f32, lean: f32, r: f32) f32 {
    const q = s.rz(s.ry(p, at, yaw), v(0, 0, 0), lean);
    var d = s.box(q, v(0, 0, 0), half, r);
    d = smax(d, (q.x * 0.62 + q.y * 0.66 + q.z * 0.30) - (half.x * 0.50 + half.y * 0.56), r);
    d = smax(d, (-q.x * 0.34 + q.y * 0.50 - q.z * 0.72) - (half.z * 0.56 + half.y * 0.36), r);
    return smax(d, (-q.x * 0.70 + q.z * 0.60 + q.y * 0.18) - (half.x * 0.52 + half.z * 0.46), r);
}
fn dress(p: V, d: f32) S {
    return s.m(smax(d * 0.85, -p.y - 0.2, 0.02), c(.crag)); // the shader lays patchy turf and strata
}
/// Three stones shoulder to shoulder: one tall, one half, one a wedge at the foot.
fn crag(p: V) S {
    var d = block(p, v(0, 0.95, 0), v(0.62, 1.20, 0.54), 0.5, -0.10, 0.07);
    d = @min(d, block(p, v(0.86, 0.48, 0.26), v(0.46, 0.66, 0.44), 1.5, 0.16, 0.24));
    d = @min(d, block(p, v(-0.62, 0.22, 0.58), v(0.40, 0.36, 0.34), 2.5, 0.05, 0.06));
    d = @min(d, block(p, v(0.34, 0.12, 0.86), v(0.22, 0.20, 0.20), 0.2, 0.2, 0.16));
    return dress(p, d);
}
/// A rounded boulder with a turf cap and one that split off it.
fn boulder(p: V) S {
    var d = block(p, v(0, 0.34, 0), v(0.84, 0.62, 0.68), 0.9, 0.08, 0.30);
    d = @min(d, block(p, v(0.92, 0.14, 0.40), v(0.32, 0.28, 0.28), 0.2, -0.2, 0.05));
    return dress(p, d);
}
/// Slabs laid like a dropped stack of plates, each slid further out.
fn ledge(p: V) S {
    var d = block(p, v(0, 0.16, 0), v(1.15, 0.26, 0.74), 0.2, 0.03, 0.05);
    d = @min(d, block(p, v(-0.26, 0.56, -0.10), v(0.76, 0.22, 0.54), 0.55, -0.06, 0.20));
    d = @min(d, block(p, v(-0.44, 0.88, -0.14), v(0.40, 0.17, 0.32), 1.1, 0.05, 0.08));
    return dress(p, d);
}
/// A round stone split by frost into a big part and a small one leaning away; a chip lies in the gap.
fn cleft(p: V) S {
    const n = v(0.93, 0.06, 0.36); // the split face, off-centre so the parts come out about seven to three
    const cut = 0.30;
    const big = block(p, v(0, 0.52, 0), v(0.95, 0.70, 0.80), 0.4, 0.05, 0.42);
    var d = smax(big, (p.x * n.x + p.y * n.y + p.z * n.z) - cut + 0.08, 0.03);
    // The small part slid out along the face and tipped.
    const pivot = v(0.35, 0, 0);
    const q = s.rz(p.sub(v(n.x, 0, n.z).mul(0.24)), pivot, -0.30).add(pivot);
    const small = smax(block(q, v(0, 0.52, 0), v(0.95, 0.70, 0.80), 0.4, 0.05, 0.42), cut + 0.08 - (q.x * n.x + q.y * n.y + q.z * n.z), 0.03);
    d = @min(d, smax(small, -p.y + 0.02, 0.02));
    d = @min(d, block(p, v(0.42, 0.10, -0.62), v(0.16, 0.12, 0.13), 1.2, 0.3, 0.06));
    return dress(p, d);
}
fn one(comptime name: []const u8, comptime f: fn (V) S, lo: V, hi: V, cell: f32) [1]Part {
    return .{.{ .name = name, .f = f, .lo = lo, .hi = hi, .cell = cell, .chain = &.{.{ .b = @enumFromInt(0) }} }};
}
pub const crag_ = one("crag", crag, v(-1.3, -0.2, -0.9), v(1.6, 2.4, 1.3), 0.060);
pub const boulder_ = one("boulder", boulder, v(-1.2, -0.2, -1.1), v(1.5, 1.2, 1.1), 0.056);
pub const ledge_ = one("ledge", ledge, v(-1.5, -0.2, -1.1), v(1.4, 1.3, 1.1), 0.054);
pub const cleft_ = one("cleft", cleft, v(-1.4, -0.2, -1.3), v(1.7, 1.5, 1.4), 0.056);
pub const all = [_][]const Part{ &crag_, &boulder_, &ledge_, &cleft_ };
