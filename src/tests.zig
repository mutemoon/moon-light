const std = @import("std");
const game = @import("sim/game.zig");
const test_cfg = @import("test_config");
const combat = @import("sim/combat.zig");
const map = @import("sim/map.zig");
const math = @import("math");
const data = game.data;
const Game = game.Game;
const expect = std.testing.expect;
const approx = std.testing.expectApproxEqAbs;

test {
    _ = @import("ecs.zig");
    _ = @import("deps.zig");
    _ = @import("keyinput.zig");
    _ = @import("pointer.zig");
    _ = @import("bar.zig");
    _ = @import("hero_select.zig");
    _ = @import("client_draft.zig");
    _ = @import("view.zig");
    _ = @import("vfx_mesh.zig");
    _ = @import("vfxtex/runtime.zig");
    _ = @import("vfx_zon.zig");
    _ = @import("net/tests.zig");
    _ = @import("net/host_tests.zig");
    _ = @import("net_play.zig");
    _ = @import("online.zig");
    _ = @import("update.zig");
    _ = @import("lobby.zig");
    _ = @import("feedback.zig");
    _ = @import("net/lan.zig");
    _ = @import("net/fleet.zig");
    _ = @import("lan_play.zig");
    _ = @import("udp.zig");
    _ = @import("audio/mixer.zig");
    _ = @import("audio/sound.zig");
    _ = @import("sim/data.zig");
    _ = @import("tests_ash.zig");
    _ = @import("tests_aatrox.zig");
    _ = @import("tests_heroes_a.zig");
    _ = @import("tests_heroes_b.zig");
    _ = @import("tests_matrix.zig");
    _ = @import("tests_arch.zig");
    _ = @import("tests_direction.zig");
    _ = @import("sim/summon.zig");
    _ = @import("sim/heroes/registry.zig");
    _ = @import("sim/map.zig");
    _ = @import("gait.zig");
}

/// Test coordinates are metres around the map centre (53,53) of the old 106-metre layout; 1 m = 100 units.
fn at(x: f32, y: f32) math.Vec2 {
    return .{ .x = 7000 + (x - 53) * 100, .y = 7000 + (y - 53) * 100 };
}

/// No fog: most scenarios here are about combat or the jungle, and place enemies beyond any sight.
fn newGame() !*Game {
    return Game.create(std.testing.allocator, .{ .seed = 7, .fog = false });
}

fn newFogGame() !*Game {
    return Game.create(std.testing.allocator, .{ .seed = 7 });
}

fn run(g: *Game, seconds: f32) void {
    const end = g.time + seconds;
    while (g.time < end and g.winner == null) g.tick();
}

/// Remove every bot so scenarios stay controlled.
fn freeze(g: *Game) void {
    for (g.heroes) |t| for (t) |e| {
        if (g.w.get(e, .bot)) |b| b.think = 1e9;
    };
}

test "brush hides a unit until an enemy steps in or it acts" {
    const g = try Game.create(std.testing.allocator, .{ .seed = 7, .sandbox = true });
    defer g.destroy();
    const T = game.map.terrain;
    // Any patch the map has.
    var spot: ?@import("math").Vec2 = null;
    for (0..140) |y| for (0..140) |x| {
        const p: @import("math").Vec2 = .{ .x = @as(f32, @floatFromInt(x)) * 100 + 50, .y = @as(f32, @floatFromInt(y)) * 100 + 50 };
        if (T.brush(p.mul(0.01)) < -0.6 and g.nav.walkable(p)) spot = p;
    };
    const foe = g.heroes[1][0];
    g.teleport(foe, spot.?);
    g.tick();
    try expect(!g.aimable(foe, 0));
    try expect(g.targetable(foe, 0)); // areas still hit
    g.w.get(foe, .unit).?.reveal = 1;
    try expect(g.aimable(foe, 0));
    g.w.get(foe, .unit).?.reveal = 0;
    g.teleport(g.player, spot.?.add(.{ .x = 60 }));
    g.tick();
    try expect(g.aimable(foe, 0));
}

test "fog: sight reaches a hero's radius and no further, even for a unit that just acted" {
    const g = try newFogGame();
    defer g.destroy();
    freeze(g);
    const me = g.heroes[0][0];
    const foe = g.heroes[1][0];
    g.teleport(me, at(30, 30));
    g.teleport(foe, at(50, 30)); // 20 m away, beyond the 14 m hero sight
    g.w.get(foe, .unit).?.reveal = 1;
    g.tick();
    try expect(g.inSight(0, at(30, 30)));
    try expect(g.inSight(0, at(42, 30)));
    try expect(!g.inSight(0, at(50, 30)));
    try expect(!g.seen(foe, 0));
    g.teleport(foe, at(38, 30)); // 8 m away: inside
    g.w.get(foe, .unit).?.reveal = 1;
    g.tick();
    try expect(g.seen(foe, 0));
}

test "damage formula: resistances and penetration" {
    try approx(@as(f32, 50), combat.mitigate(100, .physical, .{}, .{ .armor = 100 }), 0.01);
    try approx(@as(f32, 100), combat.mitigate(100, .true_damage, .{}, .{ .armor = 500 }), 0.01);
    // 100 armor, 30% pen, 10 flat -> 60 effective
    try approx(@as(f32, 62.5), combat.mitigate(100, .physical, .{ .armor_pen = 0.3, .lethality = 10 }, .{ .armor = 100 }), 0.01);
    try approx(@as(f32, 80), combat.mitigate(100, .magic, .{ .magic_pen = 0.5 }, .{ .mr = 50 }), 0.01);
}

test "shields absorb before health, kills pay gold and respawn" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    const a = g.player;
    const b = g.heroes[1][0];
    g.teleport(a, at(53, 53));
    g.teleport(b, at(53, 81));
    g.tick();
    g.w.get(b, .buffs).?.add(.{ .kind = .shield, .value = 100, .time = 5 });
    const hp0 = g.w.get(b, .health).?.hp;
    g.hit(.{ .src = a, .dst = b, .amount = 60, .dtype = .true_damage });
    g.tick();
    try expect(g.w.get(b, .health).?.hp >= hp0);
    const gold0 = g.w.get(a, .hero).?.gold;
    g.hit(.{ .src = a, .dst = b, .amount = 5000, .dtype = .true_damage });
    g.tick();
    try expect(!g.w.get(b, .unit).?.alive);
    try expect(g.w.get(a, .hero).?.kills == 1);
    try expect(g.w.get(a, .hero).?.gold >= gold0 + 260);
    run(g, g.w.get(b, .hero).?.respawn + 0.1);
    try expect(g.w.get(b, .unit).?.alive);
    try expect(g.inFountain(b));
}

test "waves leave in single file on every lane and siege minions come every third wave" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    run(g, game.first_wave + 0.1);
    var first: u32 = 0;
    var q0 = g.w.query(&.{.lane});
    while (q0.next()) |_| first += 1;
    try expect(first == 2 * 3); // single file: one doll per lane and team at a time
    run(g, 6 * Game.file_gap);
    var n: u32 = 0;
    var q = g.w.query(&.{.lane});
    while (q.next()) |_| n += 1;
    try expect(n == 2 * 3 * 6);
    // Third wave adds one siege per lane and team.
    run(g, game.wave_interval * 2);
    var siege: u32 = 0;
    var q2 = g.w.query(&.{ .lane, .unit });
    while (q2.next()) |r| siege += @intFromBool(r.get(.unit).kind == .siege);
    try expect(siege == 6);
}

test "structures unlock in order" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.tick();
    const core = g.cores[1];
    try expect(!g.targetable(core, 0));
    g.hit(.{ .src = g.player, .dst = core, .amount = 99999, .dtype = .true_damage });
    g.tick();
    try expect(g.winner == null);
    const order = [_]u8{ map.tier_outer, map.tier_inner, map.tier_high, 9, map.tier_guard }; // 9 = barracks
    for (order) |tier| {
        var q = g.w.query(&.{ .tower, .unit });
        var left: u32 = 0;
        while (q.next()) |r| {
            const t = r.get(.tower);
            const k = r.get(.unit).kind;
            if (r.get(.unit).team != 1 or k == .core or (if (k == .barracks) 9 else t.tier) != tier) {
                continue;
            }
            left += 1;
            // The next tier is protected while this one stands.
            try expect(t.vulnerable);
            g.hit(.{ .src = g.player, .dst = r.e, .amount = 99999, .dtype = .true_damage });
        }
        try expect(left == if (tier == map.tier_guard) @as(u32, 2) else 3);
        g.tick();
        g.tick();
    }
    try expect(g.targetable(core, 0));
    g.hit(.{ .src = g.player, .dst = core, .amount = 99999, .dtype = .true_damage });
    g.tick();
    try expect(g.winner.? == 0);
}

test "broken barracks strengthen the enemy wave, then relight unless the high ground is held" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    var b: game.Entity = .none;
    var q = g.w.query(&.{ .tower, .unit });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.team != 1 or r.get(.tower).lane != 1) continue;
        if (u.kind == .barracks) b = r.e;
        if (u.kind == .tower and r.get(.tower).tier == map.tier_high) g.w.kill(r.e);
    }
    g.w.flush();
    g.next_wave = 1e9;
    g.tick();
    g.hit(.{ .src = g.player, .dst = b, .amount = 99999, .dtype = .true_damage });
    g.tick();
    try expect(!g.w.get(b, .unit).?.alive and g.lane_open[1][1]);
    g.next_wave = 0;
    g.tick();
    g.next_wave = 1e9;
    run(g, 6 * Game.file_gap); // the whole file is out
    var own: u32 = 0;
    var strong: u32 = 0;
    var mq = g.w.query(&.{ .lane, .unit });
    while (mq.next()) |r| if (r.get(.lane).lane == 1) {
        own += @intFromBool(r.get(.unit).team == 1);
        strong += @intFromBool(r.get(.unit).team == 0 and r.get(.unit).empowered);
    };
    try expect(own == 5 and strong == 1);
    // Held: an attacker standing up there stops the clock.
    for (0..2) |i| {
        const t0 = g.w.get(b, .tower).?.relight;
        g.teleport(g.player, if (i == 0) map.turned(.{ .x = 2500, .y = 2500 }) else map.core);
        g.tick();
        try expect((g.w.get(b, .tower).?.relight == t0) == (i == 0));
    }
    g.w.get(b, .tower).?.relight = 0.01;
    g.tick();
    try expect(g.w.get(b, .unit).?.alive and !g.lane_open[1][1]);
}

test "high ground hides its defenders until someone climbs up or comes close" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.next_wave = 1e9;
    const foe = g.heroes[1][0];
    g.teleport(foe, map.turned(.{ .x = 2500, .y = 2500 }));
    g.teleport(g.player, map.turned(.{ .x = 5000, .y = 5000 }));
    g.tick();
    try expect(!g.seen(foe, 0) and g.seen(foe, 1) and g.seen(g.player, 1));
    g.w.get(foe, .unit).?.reveal = 1;
    try expect(g.seen(foe, 0));
    g.w.get(foe, .unit).?.reveal = 0;
    g.teleport(g.player, map.turned(.{ .x = 1500, .y = 2500 }));
    g.tick();
    try expect(g.seen(foe, 0) and g.seen(g.player, 1));
}

test "tower prefers minions, then punishes a hero who dives" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.next_wave = 1e9;
    const spot = map.turned(map.tower(1, 0)); // enemy mid outer
    var tower: game.Entity = .none;
    var q = g.w.query(&.{ .tower, .pos });
    while (q.next()) |r| if (r.get(.pos).p.dist(spot) < 1) {
        tower = r.e;
    };
    const m = g.spawnMinion(.siege, 0, 1, .{ .x = spot.x - 800, .y = spot.y }, false);
    g.teleport(g.player, .{ .x = spot.x - 700, .y = spot.y });
    const victim = g.heroes[1][0];
    g.teleport(victim, .{ .x = spot.x - 200, .y = spot.y });
    g.w.get(g.player, .health).?.hp = 580;
    g.tick();
    try expect(g.w.get(tower, .tower).?.target.eql(m));
    g.hit(.{ .src = g.player, .dst = victim, .amount = 10, .dtype = .physical });
    g.tick();
    g.tick();
    try expect(g.w.get(tower, .tower).?.target.eql(g.player));
}

test "shop: recursive component discount, boot limit, actives, passives, sell" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.tick();
    const h = g.w.get(g.player, .hero).?;
    h.gold = 10000;
    // Basic + Boot upgrade: boots (300) + dagger (250) + dagger (250) -> berserkers (1100, combine 300)
    g.command(g.player, .{ .buy = .boots });
    g.command(g.player, .{ .buy = .dagger });
    try approx(@as(f32, 9450), h.gold, 0.01);
    g.command(g.player, .{ .buy = .berserkers }); // 1100 - 300 - 250 = 550
    try approx(@as(f32, 8900), h.gold, 0.01);
    // Single-boot rule: cannot buy a second pair of boots.
    g.command(g.player, .{ .buy = .steelcaps });
    try approx(@as(f32, 8900), h.gold, 0.01);
    var n: u32 = 0;
    for (h.items) |i| n += @intFromBool(i != .none);
    try expect(n == 1);
    const ms = g.w.get(g.player, .stats).?.ms;
    g.tick();
    try approx(ms + 45, g.w.get(g.player, .stats).?.ms, 0.01);

    // 3-tier recursive recipe: 2x long_sword (700) -> ravenous_hydra (3300 - 700 = 2600)
    g.command(g.player, .{ .buy = .long_sword });
    g.command(g.player, .{ .buy = .long_sword });
    try approx(@as(f32, 8200), h.gold, 0.01);
    g.command(g.player, .{ .buy = .ravenous_hydra });
    try approx(@as(f32, 5600), h.gold, 0.01);
    try expect(h.items[1] == .ravenous_hydra and h.items[2] == .none);

    // Active: Zhonya's stasis grants untargetable & sets 120s CD
    g.command(g.player, .{ .buy = .zhonyas });
    g.command(g.player, .{ .use_item = 2 });
    try expect(g.w.get(g.player, .buffs).?.has(.stasis));
    try expect(game.kits.untargetable(g, g.player));
    try expect(h.item.stasis_cd > 119.0);

    // Sell & range check
    const before_sell = h.gold;
    g.command(g.player, .{ .sell = 0 }); // berserkers 1100 * 0.7 = 770
    try approx(before_sell + 770, h.gold, 0.5);
    g.teleport(g.player, at(53, 53));
    const out_gold = h.gold;
    g.command(g.player, .{ .buy = .boots });
    try approx(out_gold, h.gold, 0.5);
}

test "items: Sundered Sky, Black Cleaver, Death's Dance, Stridebreaker, Heartsteel, Thornmail" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    const p = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(p, .hero).?;
    const fh = g.w.get(foe, .hero).?;
    h.gold = 30000;
    fh.gold = 30000;
    g.command(p, .{ .buy = .sundered_sky });
    g.command(p, .{ .buy = .black_cleaver });
    g.command(p, .{ .buy = .stridebreaker });
    g.command(p, .{ .buy = .heartsteel });
    g.command(foe, .{ .buy = .deaths_dance });
    g.command(foe, .{ .buy = .thornmail });
    g.teleport(p, at(50, 50));
    g.teleport(foe, at(50, 50).add(.{ .x = 120, .y = 0 }));
    g.tick();

    // Charge Heartsteel over 3.1s within 700 units
    for (0..96) |_| g.tick();
    try expect(h.item.heartsteel_charge >= 3.0);

    // Basic hit: triggers Sundered Sky (6s CD), Black Cleaver shred, Heartsteel perm HP, DD stagger, Thornmail grievous
    g.w.get(p, .health).?.hp = 400;
    const fhp0 = g.w.get(foe, .health).?.hp;
    g.hit(.{ .src = p, .dst = foe, .amount = 100, .dtype = .physical, .flags = .{ .basic = true } });
    g.tick();
    try expect(h.item.sunder_cd > 5.0);
    try expect(h.item.heartsteel_hp > 5.0);
    try expect(fh.item.armor_shred >= 1);
    try expect(fh.item.dd_pool > 10.0);
    try expect(g.w.get(p, .buffs).?.has(.grievous));
    try expect(g.w.get(foe, .health).?.hp < fhp0);

    // Stridebreaker active: damages + slows enemy and grants MS
    g.command(p, .{ .use_item = 2 });
    g.tick();
    try expect(h.item.tiamat_cd > 14.0);
    try expect(g.w.get(foe, .buffs).?.has(.slow));
    try expect(g.w.get(p, .buffs).?.has(.ms));
}

test "wards & river objectives: stealth ward reveals fog, Dragon & Baron grant team buffs" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.fog = true;
    const p = g.player;
    const h = g.w.get(p, .hero).?;
    try expect(h.ward_charges == 1);
    const wp = at(50, 50);
    g.teleport(p, wp);
    g.command(p, .{ .place_ward = wp.add(.{ .x = 450, .y = 0 }) });
    g.tick();
    try expect(h.ward_charges == 0);
    try expect(h.ward_cd > 80.0);
    // Move hero far away; ward still provides sight at ward spot
    g.teleport(p, at(10, 10));
    g.tick();
    try expect(g.inSight(0, wp.add(.{ .x = 450, .y = 0 })));

    // River objectives: spawn Dragon & Baron, slay them and verify buffs
    g.objectives.pits[0].back = 0;
    g.objectives.pits[1].back = 0;
    g.tick();
    const dragon = g.objectives.pits[0].entity;
    const baron = g.objectives.pits[1].entity;
    try expect(!dragon.isNone() and !baron.isNone());
    const ad0 = g.w.get(p, .stats).?.ad;
    g.objectives.slain(g, dragon, p, g.objectives.pits[0].home);
    g.objectives.slain(g, baron, p, g.objectives.pits[1].home);
    g.tick();
    try expect(g.objectives.dragon_stacks[0] == 1);
    try expect(g.objectives.baron_t[0] > 170.0);
    try expect(g.w.get(p, .stats).?.ad > ad0 + 35.0);
}

test "abilities: rank gates, mana, cooldown, crowd control" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    const h = g.w.get(g.player, .hero).?;
    g.command(g.player, .{ .level = 3 }); // ultimate needs level 6
    try expect(h.rank[3] == 0);
    g.command(g.player, .{ .level = 2 });
    try expect(h.rank[2] == 1);
    const foe = g.heroes[1][0];
    g.teleport(g.player, at(53, 53));
    g.teleport(foe, at(58, 53));
    g.tick();
    const mp = h.mp;
    const hp = g.w.get(foe, .health).?.hp;
    cast(g, 2, 58, 53);
    try approx(mp - 45, h.mp, 0.01);
    try expect(h.cd[2] > 10);
    run(g, 0.2); // still winding up
    try approx(hp, g.w.get(foe, .health).?.hp, 5);
    run(g, 0.4);
    try expect(g.w.get(foe, .health).?.hp < hp - 30);
    try expect(g.w.get(foe, .buffs).?.has(.stun));
}

test "a stun during the windup eats the cast; a press during recovery is buffered" {
    const g = try duel(.warden);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    cast(g, 3, 51, 53);
    run(g, 0.2);
    g.w.get(g.player, .buffs).?.add(.{ .kind = .stun, .time = 0.3 });
    run(g, 0.6);
    try expect(h.kit.shell <= 0 and h.cast.slot == 255);
    cast(g, 0, 51, 53);
    run(g, 0.5);
    cast(g, 1, 51, 53); // pressed during the recovery of Q
    try approx(0, h.cd[1], 0.01);
    run(g, 0.5);
    try expect(g.w.get(g.player, .health).?.shield > 0);
}

const Vec2 = @import("math").Vec2;
fn duel(kind: data.HeroKind) !*Game {
    const g = try Game.create(std.testing.allocator, .{ .player = kind, .sandbox = true });
    while (g.w.get(g.player, .hero).?.level < 18) g.giveXp(g.player, 1000);
    for (0..5) |_| for (0..4) |i| g.command(g.player, .{ .level = @intCast(3 - i) });
    g.teleport(g.player, at(47, 53));
    g.tick();
    return g;
}
fn put(g: *Game, i: usize, x: f32, y: f32) game.Entity {
    const e = g.heroes[1][i];
    g.teleport(e, at(x, y));
    g.w.get(e, .attack).?.cd = 1e9;
    return e;
}
fn armour(g: *Game, e: game.Entity) void {
    g.w.get(e, .buffs).?.add(.{ .kind = .shield, .value = 1e5, .time = 99 });
}
fn cast(g: *Game, slot: u8, x: f32, y: f32) void {
    g.command(g.player, .{ .cast = .{ .slot = slot, .at = at(x, y) } });
}

test "warden: damage becomes cracks, mend spends them, the shell returns and pulls" {
    const g = try duel(.warden);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, 51, 53);
    g.hit(.{ .src = foe, .dst = g.player, .amount = 300, .dtype = .true_damage });
    g.tick();
    try approx(120, h.kit.cracks, 5);
    cast(g, 1, 47, 53);
    run(g, 0.5);
    try approx(0, h.kit.cracks, 0.01);
    try expect(g.w.get(g.player, .health).?.shield > 300);
    armour(g, foe);
    cast(g, 3, 51, 53);
    run(g, 0.75);
    try expect(g.w.get(foe, .buffs).?.has(.stun));
    try expect(h.kit.shell > 0);
    run(g, 3.6);
    try expect(h.kit.shell <= 0);
    try expect(g.w.get(foe, .pos).?.p.dist(g.w.get(g.player, .pos).?.p) < 300);
}

test "player attack order walks into range and last-hits" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.next_wave = 1e9;
    // Towers off: the minion walks into our outer tower's range otherwise.
    var tq = g.w.query(&.{ .tower, .stats });
    while (tq.next()) |r| r.get(.stats).range = 0;
    g.teleport(g.player, at(42, 50));
    const m = g.spawnMinion(.melee, 1, 1, at(56, 50), false);
    g.w.get(m, .health).?.hp = 5;
    const gold = g.w.get(g.player, .hero).?.gold;
    g.command(g.player, .{ .attack = m });
    run(g, 4);
    try expect(!g.w.valid(m));
    try expect(g.w.get(g.player, .hero).?.cs == 1);
    try expect(g.w.get(g.player, .hero).?.gold >= gold + 20);
}

test "blink preserves attack and attack_move orders and strikes immediately upon landing in range" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.next_wave = 1e9;
    var tq = g.w.query(&.{ .tower, .stats });
    while (tq.next()) |r| r.get(.stats).range = 0;

    const foe = g.heroes[1][0];
    const fp = at(51.5, 53);
    g.teleport(foe, fp);
    g.w.get(foe, .attack).?.cd = 1e9;
    g.teleport(g.player, at(47, 53));
    g.tick();

    const o = g.w.get(g.player, .order).?;
    const h = g.w.get(g.player, .hero).?;

    // 1. .attack order survives blink and triggers attack immediately in range.
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .attack = foe });
    g.tick();
    g.tick();
    try expect(g.w.get(foe, .health).?.hp == hp0);
    g.command(g.player, .{ .blink = fp.add(.{ .x = -80, .y = 0 }) });
    try expect(o.kind == .attack and o.target.eql(foe));
    run(g, 0.45);
    try expect(g.w.get(foe, .health).?.hp < hp0 - 10.0);

    // 2. .attack_move order survives blink and attacks immediately.
    g.teleport(g.player, at(47, 53));
    h.blink_cd = 0;
    g.w.get(g.player, .attack).?.cd = 0;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    g.tick();
    const hp1 = fhp.hp;
    g.command(g.player, .{ .attack_move = fp });
    g.tick();
    g.tick();
    g.command(g.player, .{ .blink = fp.add(.{ .x = -80, .y = 0 }) });
    try expect(o.kind == .attack_move);
    run(g, 0.45);
    try expect(fhp.hp < hp1 - 10.0);

    // 3. Plain .move order still clears on blink so player doesn't walk back.
    h.blink_cd = 0;
    g.command(g.player, .{ .move = at(45, 53) });
    g.command(g.player, .{ .blink = at(49, 53) });
    try expect(o.kind == .idle);
}

test "simulation is deterministic for a seed and matches finish" {
    if (!test_cfg.slow) return;
    var res: [2]struct { t: f32, w: ?u8, gold: f32 } = undefined;
    for (&res) |*r| {
        const g = try Game.create(std.testing.allocator, .{ .seed = 3, .autoplay = true });
        defer g.destroy();
        while (g.winner == null and g.time < 45 * 60) g.tick();
        r.* = .{ .t = g.time, .w = g.winner, .gold = g.w.get(g.player, .hero).?.total_gold };
    }
    try expect(res[0].w != null);
    try expect(res[0].t == res[1].t and res[0].gold == res[1].gold and res[0].w.? == res[1].w.?);
}

test "scale: tower shots reach every distance they are fired at" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.next_wave = 1e9;
    const spot = map.turned(map.tower(1, 0));
    // Edge of the range: the farthest shot a tower can take.
    g.teleport(g.player, .{ .x = spot.x - data.tower_stats.range + 20, .y = spot.y });
    g.w.get(g.player, .order).?.* = .{};
    const hp = g.w.get(g.player, .health).?.hp;
    run(g, 1.2);
    try expect(g.w.get(g.player, .health).?.hp < hp - 80);
    // Shots keep landing instead of piling up in the air.
    run(g, 3);
    var flying: u32 = 0;
    var q = g.w.query(&.{.proj});
    while (q.next()) |_| flying += 1;
    try expect(flying <= 1);
}

test "scale: projectiles outrun every unit, blink outdoes a step, waves start in rows" {
    const fastest = data.hero(.warden).base.ms + 120;
    try expect(data.tower_shot_speed > fastest * 2);
    for ([_]data.UnitKind{ .melee, .ranged, .siege }) |k| {
        const s = data.minion(k).projectile_speed;
        try expect(s == 0 or s > fastest);
    }
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.teleport(g.player, at(53, 53));
    g.tick();
    const from = g.w.get(g.player, .pos).?.p;
    g.command(g.player, .{ .blink = from.add(.{ .x = 2000, .y = 2000 }) });
    try approx(game.blink_range, g.w.get(g.player, .pos).?.p.dist(from), map.cell_size * 2);
    try expect(game.blink_range > g.w.get(g.player, .stats).?.ms);
    // Melee stand in front of ranged by more than their own width.
    run(g, game.first_wave - g.time + 0.05);
    var front: [2]f32 = .{ 0, 0 };
    const core = map.waypoint(1, 0, 0);
    var q = g.w.query(&.{ .lane, .unit, .pos });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.team != 0 or r.get(.lane).lane != 1) continue;
        front[@intFromBool(u.kind == .ranged)] += r.get(.pos).p.dist(core) / 3;
    }
    try expect(front[0] > front[1] + 70);
}

test "scale: a calm, wounded bot recalls" {
    const g = try newGame();
    defer g.destroy();
    g.next_wave = 1e9;
    const e = g.heroes[0][1];
    g.teleport(e, at(40, 40));
    g.w.get(e, .health).?.hp *= 0.2;
    run(g, 2);
    try expect(g.w.get(e, .hero).?.recall > 0);
}

test "surrender: everyone with a hand on the mouse must agree; bots and empty seats have no say" {
    var ro: game.Roster = @splat(@splat(.{ .control = .bot, .hero = .warden }));
    ro[0][0].control = .human;
    ro[0][1].control = .human;
    ro[1][0].control = .human;
    ro[1][4].control = .none;
    const g = try Game.create(std.testing.allocator, .{ .seed = 3, .roster = ro });
    defer g.destroy();
    // Nobody can speak for a bot, and refusing opens nothing.
    g.command(g.seatHero(2), .{ .surrender = true });
    g.command(g.seatHero(0), .{ .surrender = false });
    g.tick();
    try expect(g.surrender[0].left == 0);
    g.command(g.seatHero(0), .{ .surrender = true });
    g.tick();
    try expect(g.surrender[0].left > 0 and g.winner == null and @popCount(g.surrender[0].voters) == 2);
    g.command(g.seatHero(1), .{ .surrender = false });
    g.tick();
    try expect(g.surrender[0].left == 0 and g.surrender[0].cool > 0);
    g.command(g.seatHero(0), .{ .surrender = true });
    g.tick();
    try expect(g.surrender[0].left == 0); // too soon
    // Alone on a team: at once.
    g.command(g.seatHero(5), .{ .surrender = true });
    g.tick();
    try expect(g.winner.? == 0);
}

test "surrender: seven in ten after ten minutes, and an unanswered vote runs out" {
    const g = try Game.create(std.testing.allocator, .{ .seed = 3, .roster = @splat(@splat(.{ .control = .human, .hero = .warden })) });
    defer g.destroy();
    for (0..4) |i| g.command(g.seatHero(@intCast(i)), .{ .surrender = true });
    g.tick();
    try expect(g.winner == null);
    g.surrender[0].left = 0.02;
    g.tick();
    try expect(g.surrender[0].left == 0 and g.surrender[0].cool > 0);
    g.time = game.surrender.majority_after;
    g.surrender = @splat(.{});
    for (0..4) |i| g.command(g.seatHero(@intCast(i)), .{ .surrender = true });
    g.tick();
    try expect(g.winner.? == 1);
}

test "an empty seat stays empty: no body, no respawn, no target" {
    var ro: game.Roster = @splat(@splat(.{ .control = .bot, .hero = .warden }));
    ro[1][2].control = .none;
    const g = try Game.create(std.testing.allocator, .{ .seed = 3, .roster = ro });
    defer g.destroy();
    run(g, 60);
    const e = g.heroes[1][2];
    try expect(!g.w.get(e, .unit).?.alive and !g.seen(e, 0) and !g.seen(e, 1) and g.w.get(e, .hero).?.deaths == 0);
    try expect(g.w.get(g.heroes[1][1], .unit).?.alive);
}

test "ten players clicking across the map every tick cannot stall the simulation, and still arrive" {
    if (!test_cfg.slow) return;
    const g = try Game.create(std.testing.allocator, .{ .seed = 2, .roster = @splat(@splat(.{ .control = .human, .hero = .warden })) });
    defer g.destroy();
    var worst: i32 = map.tick_budget;
    for (0..300) |i| {
        for (0..10) |s| g.command(g.seatHero(@intCast(s)), .{ .move = if ((i + s) % 2 == 0) .{ .x = 900, .y = 13000 } else .{ .x = 13000, .y = 900 } });
        g.tick();
        worst = @min(worst, g.nav.budget);
    }
    try expect(worst > -20000); // at most one whole-map search past the limit
    const goal: math.Vec2 = .{ .x = 2400, .y = 2400 };
    for (0..10) |s| g.command(g.seatHero(@intCast(s)), .{ .move = goal });
    const from = g.w.get(g.seatHero(0), .pos).?.p.dist(goal);
    run(g, 2);
    try expect(g.w.get(g.seatHero(0), .pos).?.p.dist(goal) < from - 200 or from < 200);
}

test "jungle: camps stand at 1:30, fight back as one, give up past the leash and walk home whole" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.next_wave = 1e9;
    run(g, data.camp_first + 0.1);
    var n: usize = 0;
    for (g.camps) |c| for (c.members) |m| {
        n += @intFromBool(g.aliveUnit(m) != null);
    };
    try expect(n == 26); // 13 a half: buff, buff, turtle, 3 wolves, 5 hens, 2 bugs
    const wolves = for (g.camps) |c| {
        if (c.mark == 'w' and game.jungle.half(0) == 0) break c;
    } else unreachable;
    const big = wolves.members[0];
    const home = g.w.get(big, .pos).?.p;
    g.teleport(g.player, home.add(.{ .x = 300 }));
    g.command(g.player, .{ .attack = big });
    run(g, 2);
    for (wolves.members[0..3]) |m| try expect(g.w.get(m, .order).?.target.eql(g.player));
    // Run off: they follow to the leash, then turn home and mend.
    g.command(g.player, .{ .move = home.add(home.sub(at(53, 53)).norm().mul(-2500)) });
    run(g, 12);
    const hp = g.w.get(big, .health).?;
    try expect(hp.hp == hp.max);
    try expect(g.w.get(big, .pos).?.p.dist(home) < 60);
}

test "jungle: the blue buff monster hands its boon to the killer, and it passes on at death" {
    const g = try newGame();
    defer g.destroy();
    freeze(g);
    g.next_wave = 1e9;
    run(g, data.camp_first + 0.1);
    const blue = for (g.camps, 0..) |c, i| {
        if (c.mark == 'b' and game.jungle.half(i) == 0) break c.members[0];
    } else unreachable;
    g.teleport(g.player, g.w.get(blue, .pos).?.p.add(.{ .x = 200 }));
    g.command(g.player, .{ .attack = blue });
    run(g, 1); // first blow lands: the camp now fights back instead of mending
    g.w.get(blue, .health).?.hp = 5;
    run(g, 3);
    try expect(!g.w.valid(blue));
    const b = g.w.get(g.player, .buffs).?;
    try expect(b.has(.lunar));
    const mp_regen = g.w.get(g.player, .stats).?.mp_regen;
    try expect(mp_regen >= data.lunar_stats.mp_regen);
    const foe = g.heroes[1][0];
    g.w.get(g.player, .health).?.hp = 1;
    g.hit(.{ .src = foe, .dst = g.player, .amount = 500, .dtype = .true_damage, .flags = .{} });
    g.tick();
    try expect(g.w.get(foe, .buffs).?.has(.lunar));
}

test "sandbox switchHero resets kit, attack, buffs, and projectiles" {
    const g = try Game.create(std.testing.allocator, .{ .seed = 1, .player = .warden, .sandbox = true });
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    g.giveXp(g.player, 5000);
    h.items[0] = .boots;
    h.kit.cracks = 120;
    h.cast = .{ .slot = 0, .t = 0.2 };
    h.cd[0] = 5;
    g.w.get(g.player, .buffs).?.add(.{ .kind = .whet, .time = 4 });
    g.w.get(g.player, .attack).?.windup = 0.15;
    g.w.get(g.player, .mover).?.dash_t = 0.2;
    const foe = g.heroes[1][0];
    const my_proj = g.w.spawnWith(.{ .pos = game.comp.Position{ .p = .{}, .prev = .{} }, .proj = game.comp.Projectile{ .src = g.player, .team = 0, .speed = 1000, .dmg = 10, .dtype = .physical, .flags = .{}, .color = .{ 1, 1, 1 } } });
    const foe_proj = g.w.spawnWith(.{ .pos = game.comp.Position{ .p = .{}, .prev = .{} }, .proj = game.comp.Projectile{ .src = foe, .team = 1, .speed = 1000, .dmg = 10, .dtype = .physical, .flags = .{}, .color = .{ 1, 1, 1 } } });
    const saved_level = h.level;

    g.switchHero(g.player, .ash);
    try expect(h.kind == .ash);
    try expect(h.level == saved_level);
    try expect(h.items[0] == .boots);
    try expect(h.kit.cracks == 0);
    try expect(h.cast.slot == 255);
    try expect(h.cd[0] == 0);
    try expect(!g.w.get(g.player, .buffs).?.has(.whet));
    try expect(g.w.get(g.player, .attack).?.windup == 0);
    try expect(g.w.get(g.player, .attack).?.proj_speed == data.hero(.ash).projectile_speed);
    try expect(g.w.get(g.player, .mover).?.dash_t == 0);
    try expect(!g.w.valid(my_proj));
    try expect(g.w.valid(foe_proj));
    try expect(g.w.get(g.player, .health).?.hp == g.w.get(g.player, .health).?.max);

    g.switchHero(g.player, .warden);
    try expect(h.kind == .warden);
    try expect(g.w.get(g.player, .attack).?.proj_speed == data.hero(.warden).projectile_speed);
}

test "a hero walks around a body standing in its way, which never budges" {
    const comp = game.comp;
    const Trip = struct { seconds: f32, closest: f32 };
    const trip = struct {
        fn go(blocked: bool) !Trip {
            const g = try Game.create(std.testing.allocator, .{ .seed = 7, .sandbox = true });
            defer g.destroy();
            const lane_from = map.waypoint(2, 0, 3); // the long straight of the bottom lane
            const dir = map.waypoint(2, 0, 4).sub(lane_from).norm();
            const a = lane_from.add(dir.mul(800));
            const b = a.add(dir.mul(1400));
            try expect(g.nav.los(a, b));
            const hero = g.player;
            g.teleport(hero, a);
            const spot = a.add(dir.mul(600));
            const body = g.w.spawnWith(.{
                .pos = comp.Position{ .p = spot, .prev = spot },
                .unit = comp.Unit{ .kind = .melee, .team = 0, .radius = 40, .alive = blocked },
                .health = comp.Health{ .hp = 500, .max = 500 },
                .stats = data.Stats{ .hp = 500 },
                .mover = comp.Mover{},
                .order = comp.Order{},
            });
            g.command(hero, .{ .move = b });
            var closest: f32 = 1e9;
            const t0 = g.time;
            while (g.time - t0 < 10 and g.w.get(hero, .pos).?.p.dist(b) > 30) {
                g.tick();
                closest = @min(closest, g.w.get(hero, .pos).?.p.dist(g.w.get(body, .pos).?.p));
            }
            if (blocked) try expect(g.w.get(body, .pos).?.p.dist(spot) < 1); // never shoved aside
            return .{ .seconds = g.time - t0, .closest = closest };
        }
    }.go;
    const open = try trip(false);
    const blocked = try trip(true);
    // Barely slower than an empty lane, and never driven into the body.
    try expect(blocked.seconds < open.seconds * 1.1);
    try expect(blocked.closest > 65 + 40 - 10);
}

test "a minion walking its lane goes around a standing hero without moving it" {
    const g = try Game.create(std.testing.allocator, .{ .seed = 7, .sandbox = true });
    defer g.destroy();
    const lane_from = map.waypoint(2, 0, 3);
    const dir = map.waypoint(2, 0, 4).sub(lane_from).norm();
    const a = lane_from.add(dir.mul(800));
    const spot = a.add(dir.mul(400));
    g.teleport(g.player, spot);
    const minion = g.spawnMinion(.melee, 0, 2, a, false);
    run(g, 4);
    try expect(g.w.get(g.player, .pos).?.p.dist(spot) < 1);
    try expect(g.w.get(minion, .pos).?.p.sub(a).dot(dir) > 900); // walked past
}

test "a hero does not squeeze into a gap narrower than itself: it goes around the pair" {
    const comp = game.comp;
    const Trip = struct { seconds: f32, budged: f32 };
    const trip = struct {
        fn go(blocked: bool, lean: f32) !Trip {
            const g = try Game.create(std.testing.allocator, .{ .seed = 7, .sandbox = true });
            defer g.destroy();
            const lane_from = map.waypoint(2, 0, 3);
            const dir = map.waypoint(2, 0, 4).sub(lane_from).norm();
            const side = math.Vec2.init(-dir.y, dir.x);
            const a = lane_from.add(dir.mul(800));
            const b = a.add(dir.mul(1400));
            const hero = g.player;
            g.teleport(hero, a.add(side.mul(lean)));
            // Two standing minions 80 apart edge to edge: the hero is 130 wide.
            var pair: [2]game.Entity = undefined;
            var spots: [2]math.Vec2 = undefined;
            for (&pair, &spots, [_]f32{ -1, 1 }) |*e, *spot, s| {
                spot.* = a.add(dir.mul(600)).add(side.mul(s * (40 + 36)));
                e.* = g.w.spawnWith(.{
                    .pos = comp.Position{ .p = spot.*, .prev = spot.* },
                    .unit = comp.Unit{ .kind = .melee, .team = 0, .radius = 36, .alive = blocked },
                    .health = comp.Health{ .hp = 500, .max = 500 },
                    .stats = data.Stats{ .hp = 500 },
                    .mover = comp.Mover{},
                    .order = comp.Order{},
                });
            }
            g.command(hero, .{ .move = b });
            const t0 = g.time;
            while (g.time - t0 < 10 and g.w.get(hero, .pos).?.p.dist(b) > 30) g.tick();
            var budged: f32 = 0;
            for (pair, spots) |e, spot| budged = @max(budged, g.w.get(e, .pos).?.p.dist(spot));
            return .{ .seconds = g.time - t0, .budged = budged };
        }
    }.go;
    const open = try trip(false, 0);
    // Aimed straight at the gap, and a little off to either side of it.
    for ([_]f32{ 0, 20, -20 }) |lean| {
        const blocked = try trip(true, lean);
        try expect(blocked.seconds < open.seconds * 1.15);
        try expect(blocked.budged < 1);
    }
}

test "passing a hero, standing or coming the other way, never twitches back and forth" {
    const Run = struct { seconds: f32, flips: u32 };
    const pass = struct {
        /// `oncoming`: the other hero walks the opposite way along a line `offset` to the side.
        fn go(oncoming: bool, offset: f32) !Run {
            const g = try Game.create(std.testing.allocator, .{ .seed = 7, .sandbox = true });
            defer g.destroy();
            const lane_from = map.waypoint(2, 0, 3);
            const dir = map.waypoint(2, 0, 4).sub(lane_from).norm();
            const side = math.Vec2.init(-dir.y, dir.x);
            const a = lane_from.add(dir.mul(800));
            const b = a.add(dir.mul(1400));
            const me = g.player;
            const foe = g.heroes[1][0];
            g.teleport(me, a);
            if (oncoming) {
                g.teleport(foe, b.add(side.mul(offset)));
                g.command(foe, .{ .move = a.add(side.mul(offset)) });
            } else g.teleport(foe, a.add(dir.mul(700)).add(side.mul(offset)));
            g.command(me, .{ .move = b });
            var flips: u32 = 0;
            var last = math.Vec2{};
            const t0 = g.time;
            while (g.time - t0 < 10 and g.w.get(me, .pos).?.p.dist(b) > 30) {
                const before = g.w.get(me, .pos).?.p;
                g.tick();
                const step = g.w.get(me, .pos).?.p.sub(before);
                if (step.len() > 1) {
                    const s = step.norm();
                    if (last.len() > 0 and s.dot(last) < 0.2) flips += 1; // turned more than ~80 degrees in one tick
                    last = s;
                }
            }
            return .{ .seconds = g.time - t0, .flips = flips };
        }
    }.go;
    const open = try pass(false, 5000);
    var bad: u32 = 0;
    for ([_]bool{ false, true }) |oncoming| for ([_]f32{ 0, 15, 40, 70, 100, 125, -40, -100 }) |offset| {
        const r = try pass(oncoming, offset);
        if (r.flips > 2 or r.seconds > open.seconds * 1.3) std.debug.print("pass oncoming={} offset={d}: {d:.2}s (open {d:.2}s), {d} flips\n", .{ oncoming, offset, r.seconds, open.seconds, r.flips });
        bad += @intFromBool(r.flips > 2 or r.seconds >= open.seconds * 1.3);
    };
    try expect(bad == 0);
}

test "a wall of standing bodies across the way: walk round its end, never into it" {
    const comp = game.comp;
    const g = try Game.create(std.testing.allocator, .{ .seed = 7, .sandbox = true });
    defer g.destroy();
    const lane_from = map.waypoint(2, 0, 3);
    const dir = map.waypoint(2, 0, 4).sub(lane_from).norm();
    const side = math.Vec2.init(-dir.y, dir.x);
    const a = lane_from.add(dir.mul(800));
    const b = a.add(dir.mul(1400));
    const hero = g.player;
    g.teleport(hero, a);
    // Five minions shoulder to shoulder (gaps 30 wide), slightly off the hero's line.
    var wall: [5]game.Entity = undefined;
    var spots: [5]math.Vec2 = undefined;
    for (&wall, &spots, 0..) |*e, *spot, k| {
        spot.* = a.add(dir.mul(600)).add(side.mul((@as(f32, @floatFromInt(k)) - 1.6) * 102));
        e.* = g.w.spawnWith(.{
            .pos = comp.Position{ .p = spot.*, .prev = spot.* },
            .unit = comp.Unit{ .kind = .melee, .team = 0, .radius = 36 },
            .health = comp.Health{ .hp = 500, .max = 500 },
            .stats = data.Stats{ .hp = 500 },
            .mover = comp.Mover{},
            .order = comp.Order{},
        });
    }
    g.command(hero, .{ .move = b });
    const t0 = g.time;
    var closest: f32 = 1e9;
    while (g.time - t0 < 10 and g.w.get(hero, .pos).?.p.dist(b) > 30) {
        g.tick();
        for (wall) |e| closest = @min(closest, g.w.get(e, .pos).?.p.dist(g.w.get(hero, .pos).?.p));
    }
    try expect(g.w.get(hero, .pos).?.p.dist(b) <= 30); // got there
    try expect(g.time - t0 < 6.5);
    try expect(closest > 65 + 36 - 5); // never pressed into anyone
    for (wall, spots) |e, spot| try expect(g.w.get(e, .pos).?.p.dist(spot) < 1);
}
