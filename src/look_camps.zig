const look = @import("look.zig");
const game = @import("sim/game.zig");
const App = @import("app.zig").App;
const Sheet = look.Sheet;
const sandbox = look.sandbox;
const match = look.match;
const warm = look.warm;
const u = look.u;
const arena = look.arena;

pub fn campSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 3, .tw = 560, .th = 420 };
    a.hide_ui = true;
    try match(a, .warden, game.data.camp_first + 2, null);
    a.cam.locked = false;
    for (a.g.camps, 0..) |c, i| if (game.jungle.half(i) == 0) {
        a.cam.at = c.home;
        a.cam.zoom = 8;
        try warm(a, 0.6);
        try s.add(&.{c.mark});
    };
    try sandbox(a, .warden);
    const g = a.g;
    const kinds = [_]game.data.UnitKind{ .blue_buff, .wolf_big, .wolf, .turtle, .red_buff, .hen_big, .hen, .bug_big, .bug };
    const xs = [_]f32{ 0, 2.1, 3.3, 4.6, 6.9, 9.0, 10.0, 11.4, 13.0 };
    var ents: [kinds.len]game.Entity = undefined;
    for (kinds, xs, 0..) |k, x, i| ents[i] = g.spawnMonster(k, u(arena - 6 + x, 34), -0.6, 0);
    a.cam.at = u(arena - 2.5, 34);
    a.cam.zoom = 4.5;
    try warm(a, 0.6);
    try s.add("blue buff, wolves, turtle close");
    a.cam.at = u(arena + 3, 34);
    try s.add("red buff, hens, bugs close");
    for (ents) |e| g.hit(.{ .src = g.player, .dst = e, .amount = 120, .dtype = .physical, .flags = .{ .basic = true } });
    a.cam.at = u(arena - 1, 34);
    a.cam.zoom = 6;
    try warm(a, 0.07);
    try s.add("struck 0.07 s");
    try s.finish(topic);
}

pub fn wildSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 1, .tw = 640, .th = 360 };
    a.hide_ui = true;
    try look.matchFog(a, .warden, 45, null, false);
    a.cam.locked = false;
    a.cam.pitch = 0.98;
    a.cam.lift = 0;
    const V = struct { n: []const u8, x: f32, y: f32, z: f32 };
    for ([_]V{
        .{ .n = "blue grove", .x = 30, .y = 52, .z = 18 },
        .{ .n = "red grove", .x = 72, .y = 34, .z = 22 },
        .{ .n = "top lane", .x = 15, .y = 68, .z = 24 },
        .{ .n = "river & mid", .x = 56, .y = 84, .z = 24 },
    }) |v| {
        a.cam.at = .{ .x = v.x * 100, .y = v.y * 100 };
        a.cam.zoom = v.z;
        try s.add(v.n);
    }
    try s.finish(topic);
}
