//! Map stage 0: the plan in flat values, no engine. `zig build plan` -> zig-out/look/plan.png, plus area shares.
const std = @import("std");
const map = @import("sim/map.zig");
const png = @import("gfx/png.zig");
const T = map.terrain;
const Vec2 = @import("math.zig").Vec2;

const W = 840;
var img: [W * W * 3]u8 = undefined;

pub fn main(init: std.process.Init) !void {
    T.ensure();
    var open: f32 = 0;
    var wet: f32 = 0;
    var inner: f32 = 0;
    var total: f32 = 0;
    for (0..W) |y| for (0..W) |x| {
        const p: Vec2 = .{ .x = (@as(f32, @floatFromInt(x)) + 0.5) * T.size / W, .y = T.size - (@as(f32, @floatFromInt(y)) + 0.5) * T.size / W };
        const d = T.wall(p);
        total += 1;
        var v: [3]u8 = .{ 120, 120, 112 };
        if (d < 0) v = if (d < -0.8) .{ 20, 22, 26 } else .{ 56, 60, 66 };
        if (d < 0 and d > -3.2) inner += 1;
        if (d >= 0) {
            open += 1;
            if (T.water(p) < 0 and T.laneAt(p) < 0.5) {
                wet += 1;
                v = .{ 60, 110, 150 };
            }
            if (T.laneAt(p) > 0.5) v = .{ 196, 188, 168 };
        }
        for (map.towers) |t| for (0..2) |k| if (p.dist(map.forTeam(t.p, @intCast(k)).mul(0.01)) < 1.3) {
            v = if (k == 0) .{ 60, 120, 255 } else .{ 255, 70, 50 };
        };
        for (0..2) |k| if (p.dist(map.forTeam(map.core, @intCast(k)).mul(0.01)) < 2.4) {
            v = .{ 255, 255, 255 };
        };
        if (d >= 0 and T.brush(p) < 0) v = .{ 96, 150, 90 };
        if (d >= 0 and T.ash(p) > 0.5 and T.brush(p) > 0) v = .{ 128, 108, 92 };
        if (d < 0 and T.built(p) > 0.5) v[0] +|= 40;
        for (map.spots) |s| for (0..2) |k| if (p.dist(map.forTeam(s.p, @intCast(k)).mul(0.01)) < 0.8) switch (s.kind) {
            'L' => v = .{ 255, 200, 80 },
            'b' => v = .{ 80, 200, 255 },
            'r' => v = .{ 255, 110, 60 },
            'c' => v = .{ 230, 230, 230 },
            'w', 't', 'h', 'g' => v = .{ 200, 160, 230 },
            'P', 'R', 'J', 'S', 'K' => v = .{ 170, 120, 190 },
            else => {},
        };
        img[(y * W + x) * 3 ..][0..3].* = v;
    };
    std.debug.print("plan: open {d:.0}% of square, water {d:.0}% of open, ridge rim {d:.0}%\n", .{ open / total * 100, wet / open * 100, inner / total * 100 });
    std.Io.Dir.cwd().createDirPath(init.io, "zig-out/look") catch {};
    try png.write(init.gpa, init.io, "zig-out/look/plan.png", &img, W, W);
}
