const s = @import("sdf.zig");
const style = @import("../style.zig");
const H = @import("anatomy.zig");
const Part = H.Part;
const V = s.V;
const S = s.S;
const v = s.v;
const m = s.m;
const u = s.u;
const box = s.box;
const cap = s.cap;
const smax = s.smax;
const smin = s.smin;
fn c(x: style.Mat) u8 {
    return @intFromEnum(x);
}
fn crag(p: V) S {
    var cb = box(p, v(0, 0.42, 0), v(0.68, 0.46, 0.62), 0.02);
    cb = @min(cb, box(p, v(0.56, 0.24, 0.20), v(0.36, 0.28, 0.34), 0.02));
    cb = smax(cb, p.y - 0.86 - 0.32 * p.x, 0.015);
    var r = m(smax(cb, -p.y - 0.16, 0.015), c(.cliff));
    var core = box(p, v(-0.08, 1.12, -0.04), v(0.40, 1.02, 0.36), 0.015);
    core += 0.010 * @sin(p.z * 48.0) * s.smooth(0.4, 0.6, p.y);
    core = smax(core, p.y - 1.98 + 0.52 * p.x, 0.015);
    r = u(r, m(smax(core, -p.y - 0.10, 0.015), c(.wood)));
    r = u(r, m(box(p, v(0.30, 1.04, -0.04), v(0.03, 0.46, 0.18), 0.008), c(.lacquer)));
    r = u(r, m(box(p, v(0.33, 1.04, -0.04), v(0.014, 0.38, 0.016), 0.004), c(.lumen)));
    r = u(r, m(cap(p, v(-0.24, 1.92, -0.14), v(-0.34, 2.34, -0.22), 0.018, 0.014), c(.hemp)));
    return u(r, m(cap(p, v(0.14, 1.72, 0.14), v(0.28, 2.16, 0.24), 0.016, 0.012), c(.hemp)));
}
fn boulder(p: V) S {
    var d = box(s.rz(s.ry(p, v(0, 0.34, 0), 0.35), v(0, 0, 0), 0.12), v(0, 0, 0), v(0.72, 0.38, 0.56), 0.025);
    d = smax(d, (p.x * 0.42 + p.y * 0.72) - 0.64, 0.015);
    var r = m(smax(d, -p.y - 0.16, 0.015), c(.cliff));
    r = u(r, m(box(s.ry(p, v(0.26, 0.34, 0.12), 0.35), v(0, 0, 0), v(0.36, 0.20, 0.32), 0.018), c(.wood)));
    const rock = box(s.rz(s.ry(p, v(0.84, 0.16, 0.36), 0.9), v(0, 0, 0), -0.22), v(0, 0, 0), v(0.32, 0.24, 0.26), 0.03);
    r = u(r, m(smax(rock, -p.y - 0.14, 0.015), c(.crag)));
    return u(r, m(cap(p, v(0.18, 0.42, -0.10), v(0.56, 0.74, -0.18), 0.016, 0.013), c(.hemp)));
}
fn ledge(p: V) S {
    var beams = box(p, v(0, 0.16, -0.34), v(1.16, 0.12, 0.09), 0.015);
    beams = @min(beams, box(p, v(0, 0.16, 0.34), v(1.08, 0.12, 0.09), 0.015));
    beams = @min(beams, box(s.ry(p, v(-0.18, 0.54, 0), 0.18), v(0, 0, 0), v(0.92, 0.10, 0.08), 0.014));
    var r = m(smax(beams, -p.y - 0.15, 0.015), c(.wood));
    var slabs = box(s.ry(p, v(0.06, 0.32, 0), 0.08), v(0, 0, 0), v(1.14, 0.11, 0.74), 0.018);
    slabs = @min(slabs, box(s.rz(s.ry(p, v(-0.22, 0.68, -0.06), 0.22), v(0, 0, 0), -0.10), v(0, 0, 0), v(0.84, 0.10, 0.58), 0.018));
    slabs = @min(slabs, box(s.ry(p, v(-0.42, 0.94, -0.12), 0.38), v(0, 0, 0), v(0.48, 0.09, 0.36), 0.016));
    r = u(r, m(smax(slabs, -p.y - 0.14, 0.015), c(.cliff)));
    return u(r, m(cap(p, v(0.72, 0.32, 0.28), v(1.26, 0.38, 0.44), 0.016, 0.013), c(.hemp)));
}
fn cleft(p: V) S {
    const wall_a = box(s.rz(p, v(-0.44, 0.64, 0), 0.06), v(0, 0, 0), v(0.32, 0.68, 0.86), 0.018);
    const wall_b = box(s.rz(p, v(0.48, 0.54, 0.06), -0.24), v(0, 0, 0), v(0.30, 0.58, 0.80), 0.018);
    var r = m(smax(@min(wall_a, wall_b), -p.y - 0.16, 0.015), c(.cliff));
    r = u(r, m(box(p, v(-0.22, 0.56, 0), v(0.10, 0.54, 0.66), 0.012), c(.wood)));
    var rb: f32 = 9;
    for ([_]f32{ -0.42, -0.14, 0.14, 0.42 }) |z| rb = @min(rb, cap(p, v(-0.34, 0.94, z), v(0.42, 0.82, z), 0.016, 0.014));
    rb = @min(rb, cap(p, v(0.02, 0.92, -0.52), v(0.02, 0.92, 0.52), 0.014, 0.014));
    r = u(r, m(rb, c(.hemp)));
    var cb = smin(cap(p, v(-0.26, 0.72, -0.24), v(0.06, 0.36, -0.34), 0.042, 0.038), cap(p, v(0.06, 0.36, -0.34), v(0.76, 0.08, -0.52), 0.038, 0.034), 0.04);
    cb = @min(cb, smin(cap(p, v(-0.24, 0.66, 0.22), v(0.12, 0.30, 0.36), 0.038, 0.034), cap(p, v(0.12, 0.30, 0.36), v(0.68, 0.08, 0.58), 0.034, 0.030), 0.04));
    return u(r, m(cb, c(.lacquer)));
}
fn one(comptime name: []const u8, comptime f: fn (V) S, lo: V, hi: V, cell: f32) [1]Part {
    return .{.{ .name = name, .f = f, .lo = lo, .hi = hi, .cell = cell, .chain = &.{.{ .b = @enumFromInt(0) }} }};
}
pub const crag_ = one("crag", crag, v(-1.1, -0.2, -0.9), v(1.2, 2.45, 0.9), 0.048);
pub const boulder_ = one("boulder", boulder, v(-1.0, -0.2, -0.9), v(1.3, 1.0, 0.9), 0.048);
pub const ledge_ = one("ledge", ledge, v(-1.4, -0.2, -1.0), v(1.4, 1.2, 1.0), 0.046);
pub const cleft_ = one("cleft", cleft, v(-1.0, -0.2, -1.0), v(1.1, 1.45, 1.0), 0.044);
pub const all = [_][]const Part{ &crag_, &boulder_, &ledge_, &cleft_ };
