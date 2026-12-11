const std = @import("std");
const types = @import("types.zig");
const Game = @import("game.zig").Game;
const Entity = types.Entity;

pub const window: f32 = 60;
pub const cooldown: f32 = 90;
pub const majority_after: f32 = 600;

pub const Mask = @Int(.unsigned, types.team_size);
pub const Vote = struct {
    left: f32 = 0,
    cool: f32 = 0,
    yes: Mask = 0,
    no: Mask = 0,
    voters: Mask = 0,
};

fn people(g: *Game, team: usize) Mask {
    var m: Mask = 0;
    for (g.heroes[team], 0..) |e, i| {
        if (g.absent[team][i]) continue;
        const bot = g.w.get(e, .bot);
        if (bot == null or bot.?.think > 1e6) m |= @as(Mask, 1) << @intCast(i);
    }
    return m;
}

pub fn command(g: *Game, e: Entity, agree: bool) void {
    if (g.sandbox) return;
    const team = g.w.get(e, .unit).?.team;
    const v = &g.surrender[team];
    const bit = @as(Mask, 1) << @intCast(g.w.get(e, .hero).?.slot);
    if (people(g, team) & bit == 0) return;
    if (v.left <= 0) {
        if (!agree or v.cool > 0) return;
        v.* = .{ .left = window };
    }
    if ((v.yes | v.no) & bit != 0) return;
    if (agree) v.yes |= bit else v.no |= bit;
}

pub fn tick(g: *Game) void {
    for (&g.surrender, 0..) |*v, team| {
        v.cool = @max(0, v.cool - types.dt);
        if (v.left <= 0) continue;
        v.left -= types.dt;
        v.voters = people(g, team);
        const all: u32 = @popCount(v.voters);
        const yes: u32 = @popCount(v.yes & v.voters);
        const no: u32 = @popCount(v.no & v.voters);
        const need = if (g.time >= majority_after) (all * 7 + 9) / 10 else all;
        if (all > 0 and yes >= need) {
            if (g.winner == null) g.winner = @intCast(1 - team);
            v.* = .{};
        } else if (v.left <= 0 or all - no < need) {
            v.* = .{ .cool = cooldown };
        }
    }
}
