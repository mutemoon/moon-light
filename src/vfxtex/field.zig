pub const std = @import("std");
pub const tau: f32 = std.math.tau;
pub const pi: f32 = std.math.pi;

pub fn f32f(x: anytype) f32 {
    return @floatFromInt(x);
}
pub fn u32i(x: anytype) u32 {
    return @intCast(x);
}
pub fn seedOf(name: []const u8) u32 {
    var h: u32 = 2166136261;
    for (name) |ch| h = (h ^ ch) *% 16777619;
    return h;
}
pub fn clamp01(x: f32) f32 {
    return std.math.clamp(x, 0, 1);
}
pub fn mix(a: f32, b: f32, t: f32) f32 {
    return a + (b - a) * t;
}
pub fn sstep(e0: f32, e1: f32, x: f32) f32 {
    const t = clamp01((x - e0) / (e1 - e0));
    return t * t * (3 - 2 * t);
}
pub fn band(x: f32, c: f32, w: f32, s: f32) f32 {
    return sstep(w + s, w, @abs(x - c));
}
pub fn fract(x: f32) f32 {
    return x - @floor(x);
}
pub fn len(x: f32, y: f32) f32 {
    return @sqrt(x * x + y * y);
}
pub fn angle(x: f32, y: f32) f32 {
    return std.math.atan2(y, x);
}
pub fn rot(x: f32, y: f32, a: f32) [2]f32 {
    const c = @cos(a);
    const s = @sin(a);
    return .{ x * c - y * s, x * s + y * c };
}
pub fn hashu(a: u32, b: u32, c: u32) u32 {
    var v = a *% 0x9E3779B1 +% b *% 0x85EBCA77 +% c *% 0xC2B2AE3D;
    v ^= v >> 15;
    v *%= 0x2C1B3C6D;
    v ^= v >> 12;
    v *%= 0x297A2D39;
    return v ^ (v >> 15);
}
pub fn hash(ix: i32, iy: i32, seed: u32) f32 {
    return f32f(hashu(@bitCast(ix), @bitCast(iy), seed) >> 8) * (1.0 / 16777216.0);
}
pub fn rnd(i: u32, seed: u32) f32 {
    return hash(@intCast(i & 0x7fffffff), 7, seed);
}
fn wrap(i: i32, period: i32) i32 {
    return if (period <= 0) i else @mod(i, period);
}
fn sCurve(t: f32, quintic: bool) f32 {
    return if (quintic) t * t * t * (t * (t * 6 - 15) + 10) else t * t * (3 - 2 * t);
}
pub fn noiseP(x: f32, y: f32, seed: u32, px: i32, py: i32, quintic: bool) f32 {
    const fx = @floor(x);
    const fy = @floor(y);
    const ix: i32 = @intFromFloat(fx);
    const iy: i32 = @intFromFloat(fy);
    const tx = sCurve(x - fx, quintic);
    const x0 = wrap(ix, px);
    const x1 = wrap(ix + 1, px);
    const y0 = wrap(iy, py);
    const y1 = wrap(iy + 1, py);
    return mix(mix(hash(x0, y0, seed), hash(x1, y0, seed), tx), mix(hash(x0, y1, seed), hash(x1, y1, seed), tx), sCurve(y - fy, quintic));
}
pub fn noise(x: f32, y: f32, seed: u32) f32 {
    return noiseP(x, y, seed, 0, 0, true);
}
fn octN(x: f32, y: f32, seed: u32, oct: u32, mul_f: f32, sm: u32, comptime is_ridge: bool) f32 {
    var s: f32 = 0;
    var a: f32 = 0.5;
    var f: f32 = 1;
    var norm: f32 = 0;
    for (0..oct) |o| {
        const n = if (is_ridge) 1 - @abs(noise(x * f, y * f, seed +% u32i(o) *% sm) * 2 - 1) else noise(x * f + f32f(o) * 5.3, y * f - f32f(o) * 3.1, seed +% u32i(o) *% sm);
        s += a * (if (is_ridge) n * n else n);
        norm += a;
        a *= 0.5;
        f *= mul_f;
    }
    return s / norm;
}
pub fn fbm(x: f32, y: f32, seed: u32, oct: u32) f32 {
    return octN(x, y, seed, oct, 2.03, 101, false);
}
pub fn ridge(x: f32, y: f32, seed: u32, oct: u32) f32 {
    return octN(x, y, seed, oct, 2.1, 131, true);
}
fn octTile(u: f32, v: f32, nx: i32, ny: i32, oct: u32, amp0: f32, sm: u32, seed: u32, quintic: bool) f32 {
    var s: f32 = 0;
    var a: f32 = amp0;
    var cx = nx;
    var cy = ny;
    var norm: f32 = 0;
    for (0..oct) |o| {
        s += a * noiseP(u * f32f(cx), v * f32f(cy), seed +% u32i(o) *% sm, cx, cy, quintic);
        norm += a;
        a *= 0.5;
        cx *= 2;
        cy *= 2;
    }
    return s / norm;
}
pub fn fbmTile(u: f32, v: f32, ncell: i32, seed: u32, oct: u32) f32 {
    return octTile(u, v, ncell, ncell, oct, 0.5, 977, seed, true);
}
pub fn flowTile(u: f32, v: f32, nx: i32, ny: i32, seed: u32) f32 {
    return octTile(u, v, nx, ny, 3, 0.55, 313, seed, false);
}
pub const Cell = struct { f1: f32, f2: f32, id: u32, cx: f32, cy: f32 };
pub fn cells(x: f32, y: f32, seed: u32, jit: f32) Cell {
    return cellsPP(x, y, seed, jit, 0, 0);
}
pub fn cellsPP(x: f32, y: f32, seed: u32, jit: f32, px: i32, py: i32) Cell {
    const ix: i32 = @intFromFloat(@floor(x));
    const iy: i32 = @intFromFloat(@floor(y));
    var r: Cell = .{ .f1 = 9, .f2 = 9, .id = 0, .cx = 0, .cy = 0 };
    for ([_]i32{ -1, 0, 1 }) |dy| for ([_]i32{ -1, 0, 1 }) |dx| {
        const cx = ix + dx;
        const cy = iy + dy;
        const hx = wrap(cx, px);
        const hy = wrap(cy, py);
        const fpx = f32f(cx) + 0.5 + (hash(hx, hy, seed) - 0.5) * jit;
        const fpy = f32f(cy) + 0.5 + (hash(hx, hy, seed +% 17) - 0.5) * jit;
        const d = len(x - fpx, y - fpy);
        if (d < r.f1) {
            r.f2 = r.f1;
            r.f1 = d;
            r.id = hashu(@bitCast(hx), @bitCast(hy), seed);
            r.cx = fpx;
            r.cy = fpy;
        } else if (d < r.f2) r.f2 = d;
    };
    return r;
}
pub fn seg(px: f32, py: f32, ax: f32, ay: f32, bx: f32, by: f32) [2]f32 {
    const ex = bx - ax;
    const ey = by - ay;
    const t = clamp01(((px - ax) * ex + (py - ay) * ey) / @max(ex * ex + ey * ey, 1e-8));
    return .{ len(px - ax - ex * t, py - ay - ey * t), t };
}
pub fn lens(px: f32, py: f32, ax: f32, ay: f32, bx: f32, by: f32, w: f32, bulge: f32) f32 {
    const s = seg(px, py, ax, ay, bx, by);
    return s[0] - w * @max(std.math.sin(pi * std.math.pow(f32, clamp01(s[1]), bulge)), 0);
}
pub fn mipChain(buf: []u8, offsets: []const usize, idx: u32, size: u32, mips: u32) void {
    var s = size;
    for (1..mips) |mi| {
        const sn = @as(usize, s) * s * 4;
        const src = buf[offsets[mi - 1] + sn * idx ..][0..sn];
        const dst = buf[offsets[mi] + (sn >> 2) * idx ..][0 .. sn >> 2];
        const h = s / 2;
        for (0..h) |y| for (0..h) |x| for (0..4) |k| {
            const b = (y * 2 * s + x * 2) * 4 + k;
            dst[(y * h + x) * 4 + k] = @intCast((@as(u32, src[b]) + src[b + 4] + src[b + s * 4] + src[b + s * 4 + 4] + 2) / 4);
        };
        s /= 2;
    }
}
pub fn mipOffsets(offsets: []usize, size: u32, layers: u32) usize {
    var total: usize = 0;
    for (offsets, 0..) |*o, m| {
        o.* = total;
        const s = size >> @intCast(m);
        total += @as(usize, s) * s * 4 * layers;
    }
    return total;
}
pub fn runPool(comptime max_threads: usize, threads: usize, count: usize, ctx: anytype, comptime worker: anytype) void {
    var next = std.atomic.Value(u32).init(0);
    const nt = @min(@min(if (threads == 0) std.Thread.getCpuCount() catch 4 else threads, count), max_threads);
    const Runner = struct {
        ctx: @TypeOf(ctx),
        next: *std.atomic.Value(u32),
        count: u32,
        fn run(r: @This()) void {
            while (true) {
                const i = r.next.fetchAdd(1, .monotonic);
                if (i >= r.count) return;
                worker(r.ctx, i);
            }
        }
    };
    const job: Runner = .{ .ctx = ctx, .next = &next, .count = @intCast(count) };
    var hs: [max_threads]?std.Thread = @splat(null);
    for (0..nt) |i| hs[i] = std.Thread.spawn(.{}, Runner.run, .{job}) catch null;
    Runner.run(job);
    for (hs[0..nt]) |h| if (h) |t| t.join();
}
pub fn paintGrid(n: u32, grid: u8, tile_u: bool, tile: bool, seed: u32, t_minus1: bool, out: []u8, ctx: anytype, comptime evalFn: anytype) void {
    const g: u32 = @max(grid, 1);
    const cs = n / g;
    const frames = g * g;
    for (0..n) |j| for (0..n) |i| {
        const x = (f32f(i % cs) + 0.5) / f32f(cs) * 2 - 1;
        const y = (f32f(j % cs) + 0.5) / f32f(cs) * 2 - 1;
        const frame = u32i(j / cs) * g + u32i(i / cs);
        var v: [4]f32 = evalFn(ctx, .{ .x = x, .y = y, .u = (f32f(i) + 0.5) / f32f(n), .v = (f32f(j) + 0.5) / f32f(n), .t = if (t_minus1) (if (frames <= 1) @as(f32, 0) else f32f(frame) / f32f(frames - 1)) else f32f(frame) / f32f(frames), .frame = frame, .frames = frames, .px = 2.0 / f32f(cs), .seed = seed });
        if (!tile) v[0] *= sstep(1.0, 0.93, @max(if (tile_u) @as(f32, 0) else @abs(x), @abs(y)));
        for (0..4) |k| out[(j * n + i) * 4 + k] = @intFromFloat(clamp01(v[k]) * 255 + 0.5);
    };
}
