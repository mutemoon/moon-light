//! Body-type lineup: `zig build look -- lineup`. Every hero at the same camera, mid-jog then standing, shortest to tallest.
//! Reads 体型与步态 in docs/art.md: height spread, shoulder and head proportions, running posture.
const std = @import("std");
const look = @import("look.zig");
const App = @import("app.zig").App;
const gait = @import("gait.zig");
const sk = @import("skeleton.zig");
const Kind = @import("sim/game.zig").data.HeroKind;

pub fn lineupSheet(a: *App, topic: []const u8) !void {
    const kinds = std.enums.values(Kind);
    var order: [kinds.len]Kind = kinds[0..kinds.len].*;
    std.mem.sort(Kind, &order, {}, struct {
        fn lt(_: void, x: Kind, y: Kind) bool {
            return sk.height(@intFromEnum(x)) < sk.height(@intFromEnum(y));
        }
    }.lt);
    var s: look.Sheet = .{ .app = a, .cols = @intCast(order.len), .tw = 190, .th = 330 };
    a.hide_ui = true;
    for ([_]f32{ 3.25, 0 }) |speed| for (order) |k| {
        a.stage = .{ .kind = k, .spin = std.math.pi + 0.75, .fy = 1.7, .fd = 7.2, .pose = .{ .time = 1, .run = speed / 4.5, .stride = gait.stride(speed), .phase = 0.9 } };
        try s.add(@tagName(k));
    };
    a.stage = null;
    try s.finish(topic);
}
