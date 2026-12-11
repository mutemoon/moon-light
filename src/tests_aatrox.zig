const std = @import("std");
const game = @import("sim/game.zig");
const combat = @import("sim/combat.zig");
const math = @import("math");
const data = game.data;
const Game = game.Game;
const Vec2 = math.Vec2;
const expect = std.testing.expect;

fn at(x: f32, y: f32) Vec2 {
    return .{ .x = 7000 + (x - 53) * 100, .y = 7000 + (y - 53) * 100 };
}
fn run(g: *Game, seconds: f32) void {
    const end = g.time + seconds;
    while (g.time < end and g.winner == null) g.tick();
}
fn duel() !*Game {
    const g = try Game.create(std.testing.allocator, .{ .player = .aatrox, .sandbox = true });
    while (g.w.get(g.player, .hero).?.level < 18) g.giveXp(g.player, 1000);
    for (0..5) |_| for (0..4) |i| g.command(g.player, .{ .level = @intCast(3 - i) });
    g.teleport(g.player, at(47, 53));
    var tq = g.w.query(&.{ .tower, .stats });
    while (tq.next()) |r| r.get(.stats).range = 0;
    g.tick();
    return g;
}
fn put(g: *Game, i: usize, p: Vec2) game.Entity {
    const e = g.heroes[1][i];
    g.teleport(e, p);
    g.w.get(e, .attack).?.cd = 1e9;
    g.w.get(e, .buffs).?.add(.{ .kind = .stats, .stats = .{ .hp = 1e5 }, .time = 99 });
    g.tick();
    return e;
}

test "aatrox: passive 焦刃 extends reach and deals percent magic bonus + heal" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(49, 53));
    try expect(combat.reach(g, g.player, foe) > g.w.get(g.player, .stats).?.range + g.w.get(g.player, .unit).?.radius + g.w.get(foe, .unit).?.radius);

    g.w.get(g.player, .health).?.hp = 500;
    const my_hp0 = g.w.get(g.player, .health).?.hp;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    combat.launch(g, g.player, foe);
    run(g, 0.05);
    try expect(h.kit.aatrox.passive_cd > 5.0);
    try expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try expect(g.w.get(g.player, .health).?.hp > my_hp0);
}

test "aatrox: Q 裂斩 3 stages, sweetspot knockup + CD refund" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    h.kit.aatrox.passive_cd = 10.0;
    const foe = put(g, 0, at(47, 53).add(.{ .x = 500, .y = 0 }));
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(47, 53).add(.{ .x = 550, .y = 0 }) } });
    run(g, 0.45);
    try expect(h.kit.aatrox.q_stage == 1);
    const dmg1 = hp0 - g.w.get(foe, .health).?.hp;
    try expect(dmg1 > 0);
    try expect(h.kit.aatrox.passive_cd < 6.5);

    run(g, 0.50);
    g.teleport(foe, at(47, 53).add(.{ .x = 200, .y = 0 }));
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(47, 53).add(.{ .x = 400, .y = 0 }) } });
    run(g, 0.50);
    try expect(h.kit.aatrox.q_stage == 2);
    run(g, 0.50);
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(47, 53).add(.{ .x = 400, .y = 0 }) } });
    run(g, 0.55);
    try expect(h.kit.aatrox.q_stage == 0);
    try expect(h.cd[0] > 3.0);
}

test "aatrox: W 缚链 tethers hero and pulls with second hit after 1s" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(47, 53).add(.{ .x = 400, .y = 0 }));
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = at(47, 53).add(.{ .x = 600, .y = 0 }) } });
    run(g, 0.55);
    try expect(h.kit.aatrox.tether_t > 0.2);
    const hp1 = g.w.get(foe, .health).?.hp;
    try expect(hp1 < hp0);

    run(g, 1.0);
    try expect(h.kit.aatrox.tether_t == 0);
    try expect(g.w.get(foe, .health).?.hp < hp1);
}

test "aatrox: W trapezoid cage pulls inside and breaks on lateral exit" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const p0 = at(47, 53);
    const foe = put(g, 0, p0.add(.{ .x = 400, .y = 0 }));

    g.command(g.player, .{ .cast = .{ .slot = 1, .at = p0.add(.{ .x = 600, .y = 0 }) } });
    run(g, 0.55);
    try expect(h.kit.aatrox.tether_t > 0.2);
    const tether_c = h.kit.aatrox.tether_p;
    const hp_hit = g.w.get(foe, .health).?.hp;
    g.teleport(foe, tether_c.add(.{ .x = 180, .y = 200 }));
    run(g, 1.0);
    try expect(h.kit.aatrox.tether_t == 0);
    try expect(g.w.get(foe, .health).?.hp < hp_hit);
    run(g, 0.25);
    try expect(g.w.get(foe, .pos).?.p.dist(tether_c) < 80.0);

    h.cd[1] = 0;
    g.teleport(foe, p0.add(.{ .x = 400, .y = 0 }));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = p0.add(.{ .x = 600, .y = 0 }) } });
    run(g, 0.55);
    try expect(h.kit.aatrox.tether_t > 0.2);
    const hp_hit2 = g.w.get(foe, .health).?.hp;
    const exit_p = h.kit.aatrox.tether_p.add(.{ .x = 0, .y = 290 });
    g.teleport(foe, exit_p);
    run(g, 0.10);
    try expect(h.kit.aatrox.tether_t == 0);
    run(g, 1.0);
    try expect(g.w.get(foe, .health).?.hp >= hp_hit2);
    try expect(g.w.get(foe, .pos).?.p.dist(exit_p) < 5.0);
}

test "aatrox: W trapezoid extended far and near height bounds hold inside and break just outside" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const p0 = at(47, 53);
    const foe = put(g, 0, p0.add(.{ .x = 400, .y = 0 }));

    const Case = struct { off: Vec2, pull: bool };
    for ([_]Case{
        .{ .off = .{ .x = 340, .y = 250 }, .pull = true },
        .{ .off = .{ .x = -270, .y = 150 }, .pull = true },
        .{ .off = .{ .x = 360, .y = 0 }, .pull = false },
        .{ .off = .{ .x = -290, .y = 0 }, .pull = false },
    }) |c| {
        h.cd[1] = 0;
        g.teleport(foe, p0.add(.{ .x = 400, .y = 0 }));
        g.tick();
        g.command(g.player, .{ .cast = .{ .slot = 1, .at = p0.add(.{ .x = 600, .y = 0 }) } });
        run(g, 0.55);
        try expect(h.kit.aatrox.tether_t > 0.2);
        const tc = h.kit.aatrox.tether_p;
        const hp0 = g.w.get(foe, .health).?.hp;
        const dst_p = tc.add(c.off);
        g.teleport(foe, dst_p);
        if (c.pull) {
            run(g, 1.0);
            try expect(h.kit.aatrox.tether_t == 0);
            try expect(g.w.get(foe, .health).?.hp < hp0);
            run(g, 0.25);
            try expect(g.w.get(foe, .pos).?.p.dist(tc) < 80.0);
        } else {
            run(g, 0.10);
            try expect(h.kit.aatrox.tether_t == 0);
            run(g, 1.0);
            try expect(g.w.get(foe, .health).?.hp >= hp0);
            try expect(g.w.get(foe, .pos).?.p.dist(dst_p) < 5.0);
        }
    }
}

test "aatrox: E 掠步 dashes during Q windup without cancelling Q and resets AA" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const at_c = g.w.get(g.player, .attack).?;
    at_c.cd = 1.2;
    const foe = put(g, 0, at(47, 53).add(.{ .x = 620, .y = 0 }));
    const hp0 = g.w.get(foe, .health).?.hp;

    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(47, 53).add(.{ .x = 600, .y = 0 }) } });
    run(g, 0.10);
    try expect(h.cast.slot == 0);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = at(47, 53).add(.{ .x = 200, .y = 0 }) } });
    run(g, 0.05);
    try expect(h.cast.slot == 0);
    try expect(at_c.cd <= 0.1);
    run(g, 0.35);
    try expect(h.kit.aatrox.q_stage == 1);
    try expect(g.w.get(foe, .health).?.hp < hp0);
}

test "aatrox: E 掠步 keeps 300 dash distance with halved duration" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const pos = g.w.get(g.player, .pos).?;
    const m = g.w.get(g.player, .mover).?;

    const p0 = pos.p;
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = p0.add(.{ .x = 500, .y = 0 }) } });
    try expect(@abs(m.dash_t - 300.0 / data.aatrox.e_speed) < 0.001);
    run(g, 0.20);
    try expect(m.dash_t == 0);
    try expect(@abs(pos.p.dist(p0) - 300.0) < 2.0);

    h.cd[2] = 0;
    const p1 = pos.p;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = p1 } });
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = p1.add(.{ .x = -500, .y = 0 }) } });
    try expect(@abs(m.dash_t - 300.0 / data.aatrox.e_ult_speed) < 0.001);
    run(g, 0.14);
    try expect(m.dash_t == 0);
    try expect(@abs(pos.p.dist(p1) - 300.0) < 2.0);
}

test "aatrox: R 焚躯 boosts AD and MS and extends on takedown" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const st0 = combat.heroStats(h, g.w.get(g.player, .buffs).?);
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = at(48, 53) } });
    run(g, 0.1);
    try expect(h.kit.aatrox.ult_t > 9.0);
    const st1 = combat.heroStats(h, g.w.get(g.player, .buffs).?);
    try expect(st1.ad > st0.ad * 1.35);
    try expect(st1.ms > st0.ms * 1.5);

    run(g, 6.0);
    const t_before = h.kit.aatrox.ult_t;
    game.kits.aatrox.onHeroTakedown(g, g.player);
    try expect(h.kit.aatrox.ult_t > t_before + 4.0);
}
