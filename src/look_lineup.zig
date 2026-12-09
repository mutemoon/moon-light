//! Body-type lineup: `zig build look -- lineup` (core 11) and `lineup:0..7` (20 heroes per 5x4 sheet).
const std = @import("std");
const look = @import("look.zig");
const App = @import("app.zig").App;
const gait = @import("gait.zig");
const anim = @import("anim.zig");
const data = @import("sim/game.zig").data;
const Kind = data.HeroKind;

pub fn lineupSheet(a: *App, topic: []const u8) !void {
    const kinds = std.enums.values(Kind);
    if (std.mem.startsWith(u8, topic, "lineup:")) {
        const page = std.fmt.parseInt(usize, topic["lineup:".len..], 10) catch return error.UnknownTopic;
        const per_page: usize = 20;
        const start = page * per_page;
        if (start >= kinds.len) return error.UnknownTopic;
        const end = @min(start + per_page, kinds.len);
        var s: look.Sheet = .{ .app = a, .cols = 5, .tw = 240, .th = 320 };
        a.hide_ui = true;
        for (kinds[start..end]) |k| {
            a.stage = .{ .kind = k, .spin = -1.10, .fy = 1.48, .fd = 6.2, .pose = .{ .time = 1 } };
            try s.add(@tagName(k));
        }
        a.stage = null;
        try s.finish(topic);
        return;
    }

    var order: [data.core_hero_count]Kind = kinds[0..data.core_hero_count].*;
    std.mem.sort(Kind, &order, {}, struct {
        fn lt(_: void, x: Kind, y: Kind) bool {
            return anim.heroTop(x) < anim.heroTop(y);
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
