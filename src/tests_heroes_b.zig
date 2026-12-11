const std = @import("std");
const game = @import("sim/game.zig");
const abilities = @import("sim/abilities.zig");
const kits = @import("sim/kits.zig");
const combat = @import("sim/combat.zig");
const map = @import("sim/map.zig");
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
fn duel(kind: data.HeroKind) !*Game {
    const g = try Game.create(std.testing.allocator, .{ .player = kind, .sandbox = true });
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

test "darius: 5 bleed stacks trigger wrath +50% AD, Q outer heals, W refunds on kill, R resets at rank 3" {
    const g = try duel(.darius);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(49, 53));
    const fp = g.w.get(foe, .pos).?.p;
    const ad_base = g.w.get(g.player, .stats).?.ad;

    for (0..5) |_| {
        combat.launch(g, g.player, foe);
        run(g, 0.05);
    }
    try expect(h.kit.darius.wrath_t > 3.0);
    try expect(g.w.get(g.player, .stats).?.ad > ad_base * 1.35);

    g.w.get(g.player, .health).?.hp = 500;
    g.teleport(g.player, fp.add(.{ .x = -320, .y = 0 }));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
    run(g, 0.65);
    try expect(g.w.get(g.player, .health).?.hp > 500);

    const minion = g.spawnMinion(.melee, 1, 1, fp.add(.{ .x = -120, .y = 0 }), false);
    g.w.get(minion, .health).?.hp = 50;
    g.teleport(g.player, fp.add(.{ .x = -200, .y = 0 }));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = g.w.get(minion, .pos).?.p } });
    combat.launch(g, g.player, minion);
    run(g, 0.15);
    try expect(h.cd[1] <= 2.6);

    g.w.get(foe, .buffs).?.* = .{};
    g.w.get(foe, .health).?.hp = 100;
    g.w.get(foe, .health).?.max = 1000;
    g.teleport(g.player, fp.add(.{ .x = -200, .y = 0 }));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = fp } });
    run(g, 0.45);
    try expect(!g.w.get(foe, .unit).?.alive);
    try expect(h.cd[3] == 0);
}

test "darius: Q moves during windup, skips basic attack, hits outer blade from new pos, bleeds & heals" {
    const g = try duel(.darius);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(49, 53));
    const fp = g.w.get(foe, .pos).?.p;
    const start_p = fp.add(.{ .x = -520, .y = 0 });
    g.teleport(g.player, start_p);
    g.w.get(g.player, .health).?.hp = 500;
    g.tick();

    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
    g.command(g.player, .{ .move = fp });
    run(g, 0.60);

    const end_p = g.w.get(g.player, .pos).?.p;
    const dist_moved = end_p.dist(start_p);
    try expect(dist_moved > 100.0);
    try expect(g.w.get(g.player, .attack).?.anim == 0);
    try expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try expect(kits.darius.bleedStacks(&h.kit.darius, foe) == 1);
    try expect(g.w.get(g.player, .health).?.hp > 500.0);
}

test "mordekaiser: 3 hits ignite aura, Q isolated bonus, W shield->heal, R isolates realm & steals stats" {
    const g = try duel(.mordekaiser);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(49, 53));
    const fp = g.w.get(foe, .pos).?.p;

    for (0..3) |_| {
        combat.launch(g, g.player, foe);
        run(g, 0.05);
    }
    try expect(h.kit.mordekaiser.aura_t > 2.0);

    const hp_iso0 = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
    run(g, 0.55);
    const dmg_iso = hp_iso0 - g.w.get(foe, .health).?.hp;

    h.cd[0] = 0;
    _ = put(g, 1, fp.add(.{ .x = 40, .y = 0 }));
    const hp_m0 = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
    run(g, 0.55);
    const dmg_multi = hp_m0 - g.w.get(foe, .health).?.hp;
    try expect(dmg_iso > dmg_multi * 1.1);

    g.hit(.{ .src = foe, .dst = g.player, .amount = 800, .dtype = .physical });
    run(g, 0.05);
    try expect(h.kit.mordekaiser.pool > 20);
    g.w.get(g.player, .health).?.hp = 400;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
    run(g, 0.30);
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
    run(g, 0.10);
    try expect(g.w.get(g.player, .health).?.hp > 400);

    const outsider = g.heroes[1][1];
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = fp } });
    run(g, 0.45);
    try expect(h.kit.mordekaiser.realm_t > 4.0);
    const my_hp_r = g.w.get(g.player, .health).?.hp;
    g.hit(.{ .src = outsider, .dst = g.player, .amount = 500, .dtype = .true_damage });
    run(g, 0.05);
    try expect(g.w.get(g.player, .health).?.hp >= my_hp_r - 1.0);

    g.w.get(foe, .buffs).?.* = .{};
    g.w.get(foe, .health).?.hp = 50;
    g.hit(.{ .src = g.player, .dst = foe, .amount = 500, .dtype = .true_damage });
    run(g, 0.10);
    try expect(h.kit.mordekaiser.steal_stats.hp > 0);
    try expect(h.kit.mordekaiser.echo_t > 3.0);
}

test "mordekaiser W passive: damage dealt (AA, Q, aura) & taken, non-heroes, cap, decay, W1->W2" {
    const g = try Game.create(std.testing.allocator, .{ .player = .mordekaiser, .sandbox = true });
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const hp = g.w.get(g.player, .health).?;
    g.teleport(g.player, at(47, 53));
    var tq = g.w.query(&.{ .tower, .stats });
    while (tq.next()) |r| r.get(.stats).range = 0;
    g.tick();

    const foe = put(g, 0, at(49, 53));
    const fp = g.w.get(foe, .pos).?.p;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    combat.launch(g, g.player, foe);
    run(g, 0.05);
    const aa_dealt = foe_hp0 - g.w.get(foe, .health).?.hp;
    try expect(aa_dealt > 20.0);
    try std.testing.expectApproxEqAbs(aa_dealt * data.mordekaiser.pool_dealt_pct, h.kit.mordekaiser.pool, 0.5);

    while (h.level < 18) g.giveXp(g.player, 1000);
    for (0..5) |_| for (0..4) |i| g.command(g.player, .{ .level = @intCast(3 - i) });
    h.kit.mordekaiser.pool = 0;
    h.kit.mordekaiser.pool_hold_t = 0;

    const foe_hp_q = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
    run(g, 0.55);
    const q_dealt = foe_hp_q - g.w.get(foe, .health).?.hp;
    try expect(q_dealt > 50.0);
    try std.testing.expectApproxEqAbs(q_dealt * data.mordekaiser.pool_dealt_pct, h.kit.mordekaiser.pool, 1.0);

    h.kit.mordekaiser.pool = 0;
    h.kit.mordekaiser.stacks = 2;
    h.kit.mordekaiser.stack_t = 3.0;
    combat.launch(g, g.player, foe);
    run(g, 0.05);
    try expect(h.kit.mordekaiser.aura_t > 2.0);
    const pool_before_aura = h.kit.mordekaiser.pool;
    g.teleport(foe, at(48, 53));
    run(g, 1.20);
    try expect(h.kit.mordekaiser.pool > pool_before_aura + 1.0);
    h.kit.mordekaiser.aura_t = 0;

    g.teleport(foe, at(70, 53));
    const minion = g.spawnMinion(.melee, 1, 1, at(49, 53), false);
    g.w.get(minion, .health).?.hp = 2000;
    g.w.get(minion, .health).?.max = 2000;
    g.w.get(minion, .stats).?.armor = 0;
    g.w.get(minion, .stats).?.ms = 0;
    g.w.get(minion, .attack).?.cd = 1e9;
    g.tick();
    h.kit.mordekaiser.pool = 0;
    g.hit(.{ .src = g.player, .dst = minion, .amount = 200, .dtype = .true_damage, .flags = .{ .ability = true } });
    run(g, 0.05);
    try std.testing.expectApproxEqAbs(200.0 * data.mordekaiser.pool_dealt_pct * data.mordekaiser.pool_non_hero_scale, h.kit.mordekaiser.pool, 0.5);

    const wild = g.spawnMonster(.blue_buff, at(49, 54), 0, 0);
    g.w.get(wild, .health).?.hp = 2000;
    g.w.get(wild, .health).?.max = 2000;
    g.w.get(wild, .attack).?.cd = 1e9;
    g.tick();
    h.kit.mordekaiser.pool = 0;
    g.hit(.{ .src = g.player, .dst = wild, .amount = 200, .dtype = .true_damage, .flags = .{ .ability = true } });
    run(g, 0.05);
    try std.testing.expectApproxEqAbs(200.0 * data.mordekaiser.pool_dealt_pct * data.mordekaiser.pool_non_hero_scale, h.kit.mordekaiser.pool, 0.5);
    g.w.kill(wild);
    g.w.flush();

    var enemy_tower: game.Entity = .none;
    var twq = g.w.query(&.{ .tower, .unit });
    while (twq.next()) |r| if (r.get(.unit).team == 1 and r.get(.tower).vulnerable) {
        enemy_tower = r.e;
        break;
    };
    try expect(!enemy_tower.isNone());
    h.kit.mordekaiser.pool = 0;
    g.hit(.{ .src = g.player, .dst = enemy_tower, .amount = 200, .dtype = .true_damage, .flags = .{ .basic = true } });
    run(g, 0.05);
    try expect(h.kit.mordekaiser.pool == 0);

    h.kit.mordekaiser.pool = 0;
    g.hit(.{ .src = foe, .dst = g.player, .amount = 400, .dtype = .true_damage });
    run(g, 0.05);
    try std.testing.expectApproxEqAbs(400.0 * data.mordekaiser.pool_pct, h.kit.mordekaiser.pool, 0.5);

    h.kit.mordekaiser.pool = 0;
    g.hit(.{ .src = minion, .dst = g.player, .amount = 400, .dtype = .true_damage });
    run(g, 0.05);
    try std.testing.expectApproxEqAbs(400.0 * 0.8 * data.mordekaiser.pool_pct * data.mordekaiser.pool_non_hero_scale, h.kit.mordekaiser.pool, 0.5);
    g.w.kill(minion);
    g.w.flush();

    const cap = hp.max * data.mordekaiser.pool_max_pct;
    const floor = hp.max * data.mordekaiser.pool_min_pct;
    g.hit(.{ .src = g.player, .dst = foe, .amount = 50000, .dtype = .true_damage, .flags = .{ .ability = true } });
    run(g, 0.05);
    try std.testing.expectApproxEqAbs(cap, h.kit.mordekaiser.pool, 0.5);

    run(g, 0.80);
    try std.testing.expectApproxEqAbs(cap, h.kit.mordekaiser.pool, 0.5);
    run(g, 5.20);
    try expect(h.kit.mordekaiser.pool < cap - hp.max * 0.02);
    try expect(h.kit.mordekaiser.pool >= floor);
    run(g, 70.0);
    try std.testing.expectApproxEqAbs(floor, h.kit.mordekaiser.pool, 0.5);

    h.kit.mordekaiser.pool = floor * 0.5;
    h.kit.mordekaiser.pool_hold_t = 0;
    run(g, 5.0);
    try std.testing.expectApproxEqAbs(floor * 0.5, h.kit.mordekaiser.pool, 0.5);

    h.kit.mordekaiser.pool = cap;
    hp.hp = hp.max * 0.4;
    const hp_before_w = hp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
    try expect(h.kit.mordekaiser.pool == 0);
    try expect(h.kit.mordekaiser.w_shield_t > 4.5);
    try std.testing.expectApproxEqAbs(cap, hp.shield, 1.0);

    g.hit(.{ .src = g.player, .dst = foe, .amount = 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    run(g, 0.05);
    try expect(h.kit.mordekaiser.pool == 0);

    g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
    try expect(h.kit.mordekaiser.w_shield_t > 0);
    try expect(hp.shield > 0);

    run(g, 0.25);
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
    try expect(h.kit.mordekaiser.w_shield_t == 0);
    try expect(hp.shield == 0);
    try expect(hp.hp > hp_before_w + cap * 0.35);
    try expect(h.cd[1] > 3.0);
}

test "volibear: W mark 2nd bite heals, E shield inside circle, R disables nearby enemy tower" {
    const g = try duel(.volibear);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(49, 53));
    const fp = g.w.get(foe, .pos).?.p;

    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
    combat.launch(g, g.player, foe);
    run(g, 0.05);
    try expect(g.w.get(foe, .buffs).?.has(.stun));

    g.w.get(g.player, .health).?.hp = 500;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
    run(g, 0.25);
    try expect(h.kit.volibear.w_mark_dst.eql(foe));
    h.cd[1] = 0;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
    run(g, 0.25);
    try expect(g.w.get(g.player, .health).?.hp > 520);

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = g.w.get(g.player, .pos).?.p } });
    run(g, 1.45);
    try expect(g.w.get(g.player, .buffs).?.has(.shield));

    var tq = g.w.query(&.{ .tower, .unit, .pos });
    var enemy_tower: game.Entity = .none;
    var tw_p: Vec2 = .{};
    while (tq.next()) |r| if (r.get(.unit).kind == .tower and r.get(.unit).team == 1) {
        enemy_tower = r.e;
        tw_p = r.get(.pos).p;
        break;
    };
    g.teleport(g.player, tw_p.add(.{ .x = -250, .y = 0 }));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = tw_p } });
    run(g, 0.60);
    try expect(g.w.get(enemy_tower, .tower).?.disabled > 3.0);
}

test "sett: passive stores grit, W converts to shield + center true dmg, E stuns both sides, R carries & slams" {
    const g = try duel(.sett);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const f0 = put(g, 0, at(49, 53));
    const f1 = put(g, 1, at(45, 53));

    g.hit(.{ .src = f0, .dst = g.player, .amount = 800, .dtype = .physical });
    run(g, 0.05);
    try expect(h.kit.sett.grit > 200);

    g.teleport(g.player, at(47, 53));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = at(49, 53) } });
    run(g, 0.30);
    try expect(g.w.get(f0, .buffs).?.has(.stun));
    try expect(g.w.get(f1, .buffs).?.has(.stun));

    g.hit(.{ .src = f0, .dst = g.player, .amount = 800, .dtype = .physical });
    run(g, 0.05);
    const f0p = g.w.get(f0, .pos).?.p;
    g.teleport(g.player, f0p.add(.{ .x = -200, .y = 0 }));
    g.tick();
    g.events.clearRetainingCapacity();
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = f0p } });
    run(g, 0.35);
    try expect(h.kit.sett.grit == 0);
    try expect(g.w.get(g.player, .buffs).?.has(.shield));
    var saw_true = false;
    for (g.events.items) |ev| if (ev == .damage and ev.damage.dtype == .true_damage) {
        saw_true = true;
    };
    try expect(saw_true);

    g.teleport(g.player, f0p.add(.{ .x = -120, .y = 0 }));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = f0p.add(.{ .x = 200, .y = 0 }) } });
    run(g, 0.80);
    try expect(g.w.get(f0, .buffs).?.has(.slow));
}

test "targeted skills: no fake cast windup or free empower when no visible target is in range" {
    const cases = [_]struct { kind: data.HeroKind, slot: u8 }{
        .{ .kind = .darius, .slot = 3 },
        .{ .kind = .sett, .slot = 3 },
        .{ .kind = .camille, .slot = 3 },
        .{ .kind = .fiora, .slot = 3 },
        .{ .kind = .mordekaiser, .slot = 3 },
        .{ .kind = .irelia, .slot = 0 },
        .{ .kind = .volibear, .slot = 1 },
    };
    for (cases) |c| {
        const g = try duel(c.kind);
        defer g.destroy();
        const h = g.w.get(g.player, .hero).?;
        const foe = put(g, 0, at(95, 53));
        _ = foe;
        const fp_far = g.w.get(g.heroes[1][0], .pos).?.p;
        const mp_before = h.mp;
        g.events.clearRetainingCapacity();

        try expect(!kits.canCast(g, g.player, h, c.slot, fp_far));
        g.command(g.player, .{ .cast = .{ .slot = c.slot, .at = fp_far } });
        try expect(h.cast.slot >= 4);
        try expect(h.cast_lock == 0);
        try expect(h.cd[c.slot] == 0);
        try expect(h.mp == mp_before);
        for (g.events.items) |ev| try expect(ev != .cast);
    }

    const g = try duel(.darius);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(50, 53));
    const fp = g.w.get(foe, .pos).?.p;
    const hp_before = g.w.get(foe, .health).?.hp;
    const mp_before = h.mp;
    try expect(kits.canCast(g, g.player, h, 3, fp));
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = fp } });
    try expect(h.cast.slot == 3);
    try expect(h.mp < mp_before or data.hero(.darius).abilities[3].mana == 0 or h.rank[3] >= 3);
    run(g, 0.50);
    try expect(g.w.get(foe, .health).?.hp < hp_before);
    try expect(h.cd[3] > 20);
}
