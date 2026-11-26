//! Fog contact sheet: `zig build look -- fog`. A live match, our side's sight from above and close up.
const std = @import("std");
const look = @import("look.zig");
const App = @import("app.zig").App;
const Sheet = look.Sheet;
const warm = look.warm;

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
