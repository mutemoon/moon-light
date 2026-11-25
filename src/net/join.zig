//! A player without a screen: joins from an invite, walks about, and says what happened.
const std = @import("std");
const net_play = @import("../net_play.zig");
const game = @import("../sim/game.zig");

pub const Report = struct { ok: bool, state: []const u8, seat: u8, snapshots: u64, bad: u64, rtt_ms: f32, clock: u32, moved: f32 };

const Seat = struct { gpa: std.mem.Allocator, g: ?*game.Game = null };
fn fresh(s: *Seat) anyerror!*game.Game {
    if (s.g) |g| g.destroy();
    s.g = null;
    s.g = try game.Game.create(s.gpa, .{ .sandbox = true });
    return s.g.?;
}

pub fn run(gpa: std.mem.Allocator, io: std.Io, invite: []const u8, seconds: f32) !Report {
    var seed: [8]u8 = undefined;
    try io.randomSecure(&seed);
    const n = try net_play.NetPlay.init(gpa, io, try net_play.parseInvite(invite), std.mem.readInt(u64, &seed, .little) | 1);
    defer n.deinit();
    var seat: Seat = .{ .gpa = gpa };
    defer if (seat.g) |g| g.destroy();
    var step: u32 = 0;
    var from: ?@import("../math.zig").Vec2 = null;
    while (n.now() < seconds) : (step += 1) {
        n.pump();
        try n.client.advance(&seat, fresh);
        if (n.client.mirror) |m| {
            const at = m.g.w.get(m.g.player, .pos).?.p;
            if (from == null) from = at;
            if (step % 30 == 0) n.client.command(.{ .attack_move = game.map.forTeam(game.map.core, 1 - m.side) });
            m.g.events.clearRetainingCapacity();
        }
        const next = @as(f64, @floatFromInt(step + 1)) / 30;
        if (next > n.now()) io.sleep(.fromMilliseconds(@intFromFloat((next - n.now()) * 1000)), .awake) catch {};
    }
    const c = n.client;
    const m = c.mirror orelse return .{ .ok = false, .state = @tagName(c.state), .seat = c.seat, .snapshots = c.stats.snapshots, .bad = c.stats.bad, .rtt_ms = c.rtt, .clock = 0, .moved = 0 };
    const clock = m.g.time / game.dt;
    return .{ .ok = c.state == .playing and c.stats.bad == 0, .state = @tagName(c.state), .seat = c.seat, .snapshots = c.stats.snapshots, .bad = c.stats.bad, .rtt_ms = c.rtt, .clock = @intFromFloat(clock), .moved = m.g.w.get(m.g.player, .pos).?.p.dist(from.?) };
}
