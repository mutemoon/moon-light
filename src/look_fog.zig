//! Fog contact sheet: `zig build look -- fog`. A live match, our side's sight from above and close up.
const std = @import("std");
const look = @import("look.zig");
const App = @import("app.zig").App;
const Sheet = look.Sheet;
const warm = look.warm;
const math = @import("math.zig");
const Vec2 = math.Vec2;
const Game = @import("sim/game.zig").Game;
const map = @import("sim/game.zig").map;

pub fn fogSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 2, .tw = 800, .th = 450 };
    a.hide_ui = true;
    a.selecting = false;
    try a.newGame(.{ .seed = 7, .player = .warden, .autoplay = true, .side = 0 });
    for (0..30 * 240) |_| {
        a.g.tick();
        a.g.events.clearRetainingCapacity();
    }
    a.cam.locked = false;
    a.cam.pitch = 1.45;
    a.cam.at = .{ .x = 7000, .y = 7000 };
    a.cam.lift = 0;
    a.cam.zoom = 205;
    try warm(a, 0.3);
    try s.add("overview");
    // The edge of our sight: a little past the hero, where the veil starts.
    a.cam.pitch = 0.98;
    a.cam.at = a.g.w.get(a.g.player, .pos).?.p.add(.{ .x = 1500, .y = 500 });
    a.cam.zoom = 34;
    try warm(a, 0.3);
    try s.add("edge of sight");
    try s.finish(topic);
}

/// Minimap under fog: `zig build look -- minimap`. A live match after two minutes, our side's view, HUD on.
pub fn minimapSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 1, .tw = 1280, .th = 800 };
    a.hide_ui = false;
    a.selecting = false;
    try a.newGame(.{ .seed = 7, .player = .warden, .autoplay = true, .side = 0 });
    for (0..30 * 120) |_| {
        a.g.tick();
        a.g.events.clearRetainingCapacity();
    }
    a.cam.locked = false;
    try warm(a, 0.5);
    try s.add("minimap");
    try s.finish(topic);
}

/// Fog edge over time: our hero walks into a spot that no friend of ours sees, then out again. Frames from the
/// spot's own camera, so the veil and the ground fade read as they happen (0.1, 0.25, 0.5 and 1 s after each step).
pub fn fadeSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 3, .tw = 640, .th = 360 };
    a.hide_ui = true;
    a.selecting = false;
    try a.newGame(.{ .seed = 7, .player = .warden, .autoplay = false, .side = 0 });
    for (0..30) |_| {
        a.g.tick();
        a.g.events.clearRetainingCapacity();
    }
    const home = a.g.w.get(a.g.player, .pos).?.p;
    // The first cell far from home that our side cannot see: the camera looks at it, the hero starts away from it.
    const n = Game.sight_n;
    var spot = home;
    for (0..n * n) |i| {
        if (a.g.sightGrid()[0][i] != 0) continue;
        const c = Vec2.init((@as(f32, @floatFromInt(i % n)) + 0.5) * map.unit_per_m, (@as(f32, @floatFromInt(i / n)) + 0.5) * map.unit_per_m);
        if (c.dist(home) > 3000) {
            spot = c;
            break;
        }
    }
    a.cam.locked = false;
    a.cam.pitch = 0.98;
    a.cam.at = spot;
    a.cam.lift = 0;
    a.cam.zoom = 26;
    try warm(a, 1.2);
    try s.add("unseen");
    const steps = [_]struct { to: Vec2, names: [4][]const u8 }{
        .{ .to = spot, .names = .{ "in +0.1 s", "in +0.25 s", "in +0.5 s", "in +1 s" } },
        .{ .to = home, .names = .{ "out +0.1 s", "out +0.25 s", "out +0.5 s", "out +1 s" } },
    };
    for (steps) |st| {
        const pos = a.g.w.get(a.g.player, .pos).?;
        pos.p = st.to;
        pos.prev = st.to;
        var t: f32 = 0;
        for ([_]f32{ 0.1, 0.25, 0.5, 1.0 }, st.names) |at, name| {
            try warm(a, at - t);
            t = at;
            try s.add(name);
        }
    }
    try s.finish(topic);
}
