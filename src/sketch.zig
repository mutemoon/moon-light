//! Design stage 0: silhouettes and value blocks straight from SDFs, no engine. `zig build sketch` -> zig-out/look/sketch.png
//! Columns: front 3/4, front, side, back 3/4, game camera (black), then front 3/4 in value blocks, then 48px.
const std = @import("std");
const s = @import("sculpt/sdf.zig");
const png = @import("gfx/png.zig");
const subject = @import("sculpt/sketch_warden.zig");
const V = s.V;
const v = s.v;

const T = 300;
const cols = 7;
const rows = subject.all.len;
const W = cols * (T + 2);
const H = rows * (T + 2);
const tone = [_][3]f32{ .{ 0.46, 0.43, 0.40 }, .{ 0.20, 0.20, 0.24 }, .{ 0.88, 0.86, 0.82 }, .{ 1.0, 0.62, 0.18 }, .{ 0.22, 0.42, 0.72 } };
const views = [_][2]f32{ .{ 0.55, 0.10 }, .{ 0.0, 0.06 }, .{ 1.57, 0.06 }, .{ 2.7, 0.15 }, .{ 0.45, 0.98 }, .{ 0.55, 0.10 } };

var img: [W * H * 3]u8 = @splat(232);

fn ray(f: *const fn (V) s.S, yaw: f32, pitch: f32, x: f32, y: f32) ?struct { p: V, m: u8 } {
    // Camera in front (+x) at yaw 0.
    const fwd = v(-@cos(yaw) * @cos(pitch), -@sin(pitch), -@sin(yaw) * @cos(pitch));
    const right = fwd.cross(v(0, 1, 0)).norm();
    const up = right.cross(fwd);
    var p = v(0, 1.22, 0).sub(fwd.mul(4)).add(right.mul(x)).add(up.mul(y));
    var t: f32 = 0;
    for (0..140) |_| {
        const d = f(p);
        if (d.d < 0.003) return .{ .p = p, .m = d.m };
        const st = @max(d.d * 0.7, 0.002);
        p = p.add(fwd.mul(st));
        t += st;
        if (t > 8) return null;
    }
    return null;
}

fn cell(i: usize) void {
    const c = i % cols;
    const r = i / cols;
    const f = subject.all[r];
    const vw = if (c == 6) views[4] else views[c];
    const small = c == 6;
    for (0..T) |yy| for (0..T) |xx| {
        var px = xx;
        var py = yy;
        if (small) { // 48px thumbnail, enlarged without smoothing
            px = xx * 48 / T * T / 48 + 3;
            py = yy * 48 / T * T / 48 + 3;
        }
        const x = (@as(f32, @floatFromInt(px)) / T - 0.5) * 3.0;
        const y = (0.5 - @as(f32, @floatFromInt(py)) / T) * 3.0;
        const h = ray(f, vw[0], vw[1], x, y) orelse continue;
        var col: [3]f32 = .{ 0.06, 0.06, 0.07 };
        if (c == 5) {
            const e: f32 = 0.004;
            const n = v(f(h.p.add(v(e, 0, 0))).d - f(h.p.sub(v(e, 0, 0))).d, f(h.p.add(v(0, e, 0))).d - f(h.p.sub(v(0, e, 0))).d, f(h.p.add(v(0, 0, e))).d - f(h.p.sub(v(0, 0, e))).d).norm();
            const l = 0.62 + 0.38 * n.dot(v(0.5, 0.7, 0.5).norm());
            col = tone[h.m];
            for (&col) |*k| k.* *= if (h.m == 3) 1 else l;
        }
        const o = ((r * (T + 2) + yy) * W + c * (T + 2) + xx) * 3;
        for (0..3) |k| img[o + k] = @intFromFloat(std.math.clamp(col[k], 0, 1) * 255);
    };
}
var next: std.atomic.Value(usize) = .init(0);
fn worker() void {
    while (true) {
        const i = next.fetchAdd(1, .monotonic);
        if (i >= cols * rows) return;
        cell(i);
    }
}
pub fn main(init: std.process.Init) !void {
    var th: [8]std.Thread = undefined;
    for (&th) |*t| t.* = try std.Thread.spawn(.{}, worker, .{});
    for (th) |t| t.join();
    // Mirror overlap of the front view: lower is more asymmetric.
    for (0..rows) |r| {
        var both: f32 = 0;
        var any: f32 = 0;
        for (0..T) |y| for (0..T) |x| {
            const o = (r * (T + 2) + y) * W + 1 * (T + 2);
            const a = img[(o + x) * 3] < 100;
            const b = img[(o + T - 1 - x) * 3] < 100;
            if (a or b) any += 1;
            if (a and b) both += 1;
        };
        std.debug.print("{c}: mirror {d:.2}\n", .{ 'A' + @as(u8, @intCast(r)), both / any });
    }
    std.Io.Dir.cwd().createDirPath(init.io, "zig-out/look") catch {};
    try png.write(init.gpa, init.io, "zig-out/look/sketch.png", &img, W, H);
}
