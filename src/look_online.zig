//! Contact sheets of everything that needs a server: the lobby, a LAN room, a remote match.
const std = @import("std");
const game = @import("sim/game.zig");
const view = @import("view.zig");
const App = @import("app.zig").App;
const Sheet = @import("look.zig").Sheet;

/// `lobby:URL|EMAIL|PASSWORD`: sign in to a local control plane, open a room, start it, and play a moment.
pub fn lobbySheet(a: *App, spec: []const u8) !void {
    const online = @import("online.zig");
    var it = std.mem.splitScalar(u8, spec, '|');
    const url = it.first();
    const email = it.next() orelse return error.BadTopic;
    const pass = it.next() orelse return error.BadTopic;
    a.online = try online.Online.start(a.gpa, a.io, url, null);
    const o = a.online.?;
    a.lobby_open = true;
    var sh: Sheet = .{ .app = a, .cols = 3, .tw = 960, .th = 540 };
    try settle(a, 0.5);
    try sh.add("sign in");
    o.send("login", .{ .email = .{ .v = email }, .password = .{ .v = pass }, .platform = .client });
    try settle(a, 3);
    try sh.add("lobby");
    a.lobby.making = true;
    try settle(a, 0.3);
    try sh.add("make");
    a.lobby.making = false;
    o.send("createRoom", .{ .name = .{ .v = "夜烧" }, .password = null, .hidden = true });
    for (1..4) |k| o.send("arrangeSeat", .{ .team = 1, .slot = @intCast(k), .kind = .bot });
    try settle(a, 2.5);
    try sh.add("room");
    o.send("startRoom", .{});
    try settle(a, 5);
    try sh.add("match");
    const playing = a.net != null and a.net.?.client.mirror != null;
    const seat: u8 = if (a.net) |n| n.client.seat else 255;
    try a.leaveNet();
    try settle(a, 1);
    try sh.add("left");
    // The server drops an empty match after a while and reports it.
    try settle(a, 22);
    try sh.add("result");
    try sh.finish("lobby");
    o.view(&a.lobby.v);
    const v = &a.lobby.v;
    std.debug.print("{{\"ok\":{},\"state\":\"{t}\",\"seat\":{d},\"result\":{},\"failure\":\"{?t}\"}}\n", .{ playing and v.lobby.result != null, v.state, seat, v.lobby.result != null, v.failure });
    o.send("logout", .{});
    try settle(a, 1);
}
/// Host a LAN room (port 27600 must be free), choose bots, start, give up.
pub fn lanSheet(a: *App, topic: []const u8) !void {
    var s: Sheet = .{ .app = a, .cols = 2, .tw = 960, .th = 540 };
    a.hostLan();
    const h = a.hosted orelse return error.NoRoom;
    try settle(a, 1.5);
    try s.add("empty");
    h.gate.bots.store(0b0110000010, .monotonic);
    try settle(a, 0.3);
    try s.add("bots");
    h.gate.begin.store(true, .release);
    try settle(a, 3);
    a.hold_board = true;
    try settle(a, 0.1);
    try s.add("started");
    a.hold_board = false;
    const began = a.net.?.client.mirror != null and !a.g.absent[0][1] and a.g.absent[0][2];
    a.g.command(a.g.player, .{ .surrender = true });
    try settle(a, 1);
    try s.add("gave up");
    try s.finish(topic);
    std.debug.print("{{\"ok\":{},\"winner\":{?d}}}\n", .{ began and a.g.winner != null, a.g.winner });
    try a.leave();
}
/// Real time, frames not drawn.
fn settle(a: *App, secs: f32) !void {
    const clock = std.Io.Clock.awake;
    const t0 = clock.now(a.io);
    while (@as(f32, @floatFromInt(t0.durationTo(clock.now(a.io)).nanoseconds)) / 1e9 < secs) {
        try a.frame(1.0 / 60.0, false);
        a.io.sleep(.fromMilliseconds(14), clock) catch {};
    }
}

/// `net:HOST:PORT/CODE`: join a running server in real time, walk up mid, and shoot what the player sees.
pub fn netSheet(a: *App, invite: []const u8) !void {
    a.ident = @as(u64, @intCast(std.Io.Clock.real.now(a.io).nanoseconds)) | 1;
    a.join(invite);
    if (a.net == null) return error.BadInvite;
    var sh: Sheet = .{ .app = a, .cols = 2, .tw = 960, .th = 540 };
    const clock = std.Io.Clock.awake;
    const t0 = clock.now(a.io);
    var last = t0;
    var orders: f32 = 0;
    for ([_]f32{ 4, 25, 45, 65 }) |until| {
        while (@as(f32, @floatFromInt(t0.durationTo(clock.now(a.io)).nanoseconds)) / 1e9 < until) {
            const now = clock.now(a.io);
            const dt: f32 = @as(f32, @floatFromInt(last.durationTo(now).nanoseconds)) / 1e9;
            last = now;
            try a.frame(@min(dt, 0.1), false);
            orders -= dt;
            if (orders <= 0 and !a.selecting) {
                orders = 1;
                a.g.command(a.g.player, .{ .level = 0 });
                a.g.command(a.g.player, .{ .attack_move = game.map.forTeam(game.map.core, 1 - @import("view_state.zig").side) });
            }
            a.io.sleep(.fromMilliseconds(8), clock) catch {};
        }
        try sh.add("net");
    }
    try sh.finish("net");
    const c = a.net.?.client;
    std.debug.print("{{\"ok\":{},\"seat\":{d},\"rtt_ms\":{d:.1},\"snapshots\":{d},\"stalls\":{d},\"skips\":{d},\"bad\":{d},\"delay\":{d:.1}}}\n", .{ c.mirror != null and c.stats.bad == 0, c.seat, c.rtt, c.stats.snapshots, c.stats.stalls, c.stats.skips, c.stats.bad, c.delay });
}
