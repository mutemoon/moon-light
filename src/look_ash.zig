//! 隙's casts for `look cast:ash:*`: R needs three presses, E needs a wall.
const game = @import("sim/game.zig");
const App = @import("app.zig").App;
const Vec2 = @import("math").Vec2;
const ash = game.kits.ash;

fn findWall(g: *game.Game, from: Vec2) ?struct { dir: Vec2, w: ash.Wall } {
    var i: usize = 0;
    while (i < 64) : (i += 1) {
        const dir = Vec2.fromAngle(@as(f32, @floatFromInt(i)) * 0.098);
        if (ash.wallAhead(g, from, from.add(dir.mul(600)), 600)) |w| return .{ .dir = dir, .w = w };
    }
    return null;
}

/// Issue the cast for `slot` aimed at `at`, setting up what the kit needs. The camera follows E to its wall.
pub fn cast(a: *App, slot: u8, at: Vec2) void {
    const g = a.g;
    var me = g.w.get(g.player, .pos).?.p;
    var target = at;
    switch (slot) {
        3 => { // a zigzag through the two dummies, the heavy last leg ending on the first
            const d0 = g.w.get(g.heroes[1][0], .pos).?.p;
            const d1 = g.w.get(g.heroes[1][1], .pos).?.p;
            for ([_]Vec2{ d1.add(.{ .x = 120, .y = -180 }), d0.add(.{ .x = 260, .y = 260 }), d0.add(.{ .x = -60, .y = -40 }) }) |p| g.command(g.player, .{ .cast = .{ .slot = 3, .at = p } });
        },
        2 => { // walk the ring until a wall is in reach, stand there, vault off it toward the dummies
            if (findWall(g, me) == null) {
                const k: f32 = 14000.0 / 106.0;
                me = .{ .x = 45 * k, .y = 55 * k };
                g.teleport(g.player, me);
                g.teleport(g.heroes[1][0], me.add(.{ .x = 280, .y = 140 }));
                g.teleport(g.heroes[1][1], me.add(.{ .x = 340, .y = -140 }));
                target = g.w.get(g.heroes[1][0], .pos).?.p;
            }
            if (findWall(g, me)) |fw| {
                g.command(g.player, .{ .cast = .{ .slot = 2, .at = me.add(fw.dir.mul(600)) } });
                g.command(g.player, .{ .aim = fw.w.p.add(fw.w.n.mul(800)).add(target.sub(fw.w.p).norm().mul(300)) });
                a.cam.at = fw.w.p.add(fw.w.n.mul(350));
                return;
            }
            g.command(g.player, .{ .cast = .{ .slot = 2, .at = target } });
        },
        else => g.command(g.player, .{ .cast = .{ .slot = slot, .at = at } }),
    }
}
