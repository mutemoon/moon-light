//! Brush contact sheet: `zig build look -- brush`.
const std = @import("std");
const look = @import("look.zig");
const App = @import("app.zig").App;
const Vec2 = @import("math.zig").Vec2;
const Sheet = look.Sheet;
const sandbox = look.sandbox;
const warm = look.warm;
const u = look.u;

/// Brush thins to glass around our own hero and closes again behind; an enemy inside leaves it whole.
pub fn brushSheet(a: *App, topic: []const u8) !void {
    const T = @import("sim/map.zig").terrain;
    const um = @import("sim/map.zig").unit_per_m;
    var s: Sheet = .{ .app = a, .cols = 3, .tw = 560, .th = 420 };
    a.hide_ui = true;
    try sandbox(a, .warden);
    const g = a.g;
    // The largest patch on our half, and the cell of it nearest its middle.
    var cnt: [256]u32 = @splat(0);
    var sum: [256]Vec2 = @splat(.{ .x = 0, .y = 0 });
    var y: f32 = 0.5;
    while (y < T.size) : (y += 1) {
        var x: f32 = 0.5;
        while (x < T.size - y) : (x += 1) {
            const id = T.brushAt(.{ .x = x, .y = y });
            cnt[id] += 1;
            sum[id] = sum[id].add(.{ .x = x, .y = y });
        }
    }
    var best: usize = 1;
    for (cnt[1..], 1..) |n, i| if (n > cnt[best]) {
        best = i;
    };
    const mid = sum[best].mul(1 / @as(f32, @floatFromInt(cnt[best])));
    var c = mid;
    var far: f32 = 1e9;
    y = 0.5;
    while (y < T.size) : (y += 0.5) {
        var x: f32 = 0.5;
        while (x < T.size - y) : (x += 0.5) {
            const q: Vec2 = .{ .x = x, .y = y };
            if (T.brushAt(q) != best or T.brush(q) > -0.6) continue;
            const d = q.dist(mid);
            if (d < far) {
                far = d;
                c = q;
            }
        }
    }
    var out = c;
    while (T.brushAt(out) == best) out.x += 0.5;
    out.x += 1.6;
    std.debug.print("brush patch {d}: {d} cells, heart {d:.1},{d:.1}\n", .{ best, cnt[best], c.x, c.y });
    for (g.heroes[1]) |e| g.teleport(e, u(110, 60));
    a.cam.locked = false;
    a.cam.at = c.add(.{ .x = 1, .y = 0 }).mul(um);
    a.cam.zoom = 11;
    const Shot = struct { n: []const u8, p: Vec2, secs: f32, foe: bool = false };
    for ([_]Shot{
        .{ .n = "outside", .p = out, .secs = 0.8 },
        .{ .n = "stepped in 0.1 s", .p = c, .secs = 0.1 },
        .{ .n = "inside", .p = c, .secs = 0.8 },
        .{ .n = "at the rim", .p = out.add(.{ .x = -2.3, .y = 0 }), .secs = 0.8 },
        .{ .n = "left 0.15 s", .p = out, .secs = 0.15 },
        .{ .n = "enemy inside", .p = out.add(.{ .x = 4, .y = 0 }), .secs = 0.8, .foe = true },
    }) |sh| {
        g.teleport(g.player, sh.p.mul(um));
        if (sh.foe) g.teleport(g.heroes[1][0], c.mul(um));
        try warm(a, sh.secs);
        try s.add(sh.n);
    }
    a.cam.zoom = 22;
    g.teleport(g.player, c.mul(um));
    try warm(a, 0.8);
    try s.add("inside, far");
    try s.finish(topic);
}
