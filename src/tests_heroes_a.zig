//! Unit tests for Milestone 2 heroes: riven (缺), fiora (甄), irelia (翎), camille (弦).
const std = @import("std");
const game = @import("sim/game.zig");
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

// ------------------------------------------------------------------- riven 缺

test "riven: passive 聚芒 stacks on casts and empowers next basic attack" {
    const g = try duel(.riven);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(48.5, 53));
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = at(48.5, 53) } });
    try expect(h.kit.riven.passive_stacks == 1);
    const hp0 = g.w.get(foe, .health).?.hp;
    combat.launch(g, g.player, foe);
    run(g, 0.05);
    try expect(h.kit.riven.passive_stacks == 0);
    try expect(g.w.get(foe, .health).?.hp < hp0 - 100);
}

test "riven: Q 3 stages knockback, W stuns, E dashes with shield during Q, R1->R2 executes" {
    const g = try duel(.riven);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(48.5, 53));
    const foe_p0 = g.w.get(foe, .pos).?.p;

    // R1 buffs range & AD.
    const ad0 = g.w.get(g.player, .stats).?.ad;
    const rng0 = g.w.get(g.player, .stats).?.range;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = foe_p0 } });
    run(g, 0.45);
    try expect(h.kit.riven.ult_t > 10.0);
    try expect(g.w.get(g.player, .stats).?.ad > ad0 * 1.15);
    try expect(combat.reach(g, g.player, foe) > rng0 + 60.0);

    // E shield & instant W stun (0 windup, 0.25s cast lock; damage settles on the next tick).
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = foe_p0 } });
    try expect(g.w.get(g.player, .buffs).?.has(.shield));
    const hp_before_w = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = foe_p0 } });
    try expect(g.w.get(foe, .buffs).?.has(.stun));
    try expect(h.cast.slot == 255);
    try expect(h.cast_lock >= 0.24 and h.cast_lock <= 0.26);
    g.tick();
    try expect(g.w.get(foe, .health).?.hp < hp_before_w - 50.0);
    run(g, 0.30);

    // Q1 -> Q2 -> Q3 knocks back.
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = g.w.get(foe, .pos).?.p } });
    run(g, 0.60);
    try expect(h.kit.riven.q_stage == 1);
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = g.w.get(foe, .pos).?.p } });
    run(g, 0.60);
    try expect(h.kit.riven.q_stage == 2);
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = g.w.get(foe, .pos).?.p } });
    run(g, 0.45);
    try expect(h.kit.riven.q_stage == 0);

    // R2 Wind Slash cone damage.
    run(g, 0.30);
    const hp_before_r2 = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = g.w.get(foe, .pos).?.p } });
    run(g, 0.45);
    try expect(g.w.get(foe, .health).?.hp < hp_before_r2 - 80.0);
    try expect(h.kit.riven.ult_t == 0);
}

test "riven: Q dashes fixed distance on ground, stops before targeted enemy without overlap" {
    // 1. Untargeted ground Q1/Q2/Q3 always travel fixed distances regardless of cursor proximity.
    {
        const g = try duel(.riven);
        defer g.destroy();
        _ = put(g, 0, at(60, 53));

        const p0 = g.w.get(g.player, .pos).?.p;
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = p0.add(.{ .x = 100, .y = 0 }) } });
        run(g, 0.60);
        const p1 = g.w.get(g.player, .pos).?.p;
        const d1 = p1.dist(p0);
        try expect(d1 >= 215.0 and d1 <= 230.0);

        g.command(g.player, .{ .cast = .{ .slot = 0, .at = p1.add(.{ .x = 100, .y = 0 }) } });
        run(g, 0.60);
        const p2 = g.w.get(g.player, .pos).?.p;
        const d2 = p2.dist(p1);
        try expect(d2 >= 215.0 and d2 <= 230.0);

        g.command(g.player, .{ .cast = .{ .slot = 0, .at = p2.add(.{ .x = 100, .y = 0 }) } });
        run(g, 0.45);
        const p3 = g.w.get(g.player, .pos).?.p;
        const d3 = p3.dist(p2);
        try expect(d3 >= 255.0 and d3 <= 270.0);
    }

    // 2. Targeted Q stops right in front of mid/close enemy without passing or overlapping, and hits when point-blank.
    {
        const g = try duel(.riven);
        defer g.destroy();
        const foe = put(g, 0, at(49, 53));
        const u = g.w.get(g.player, .unit).?;
        const tu = g.w.get(foe, .unit).?;
        const min_sep = u.radius + tu.radius;

        const p0 = g.w.get(g.player, .pos).?.p;
        const foe_p = g.w.get(foe, .pos).?.p;
        const hp0 = g.w.get(foe, .health).?.hp;
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = foe_p.add(.{ .x = 30, .y = 0 }) } });
        run(g, 0.60);
        const p1 = g.w.get(g.player, .pos).?.p;
        try expect(p1.x > p0.x);
        try expect(p1.x < foe_p.x);
        try expect(p1.dist(foe_p) >= min_sep - 1.0);
        try expect(g.w.get(foe, .health).?.hp < hp0 - 30.0);

        // 3. Point-blank enemy: Q2 dashes essentially 0 distance, stays non-overlapping, still hits.
        g.teleport(g.player, at(47, 53));
        g.teleport(foe, at(47, 53).add(.{ .x = min_sep + 2.0, .y = 0 }));
        g.tick();
        const pb_start = g.w.get(g.player, .pos).?.p;
        const pb_foe = g.w.get(foe, .pos).?.p;
        const hp1 = g.w.get(foe, .health).?.hp;
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = pb_foe } });
        run(g, 0.45);
        const pb_end = g.w.get(g.player, .pos).?.p;
        try expect(pb_end.dist(pb_start) < 5.0);
        try expect(pb_end.x < pb_foe.x);
        try expect(pb_end.dist(pb_foe) >= min_sep - 1.0);
        try expect(g.w.get(foe, .health).?.hp < hp1 - 30.0);
    }

    // 4. Distant targeted enemy (> fixed range) still dashes the full fixed Q1 distance toward enemy.
    {
        const g = try duel(.riven);
        defer g.destroy();
        const foe = put(g, 0, at(52, 53));
        const p0 = g.w.get(g.player, .pos).?.p;
        const foe_p = g.w.get(foe, .pos).?.p;
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = foe_p } });
        run(g, 0.45);
        const p1 = g.w.get(g.player, .pos).?.p;
        const d = p1.dist(p0);
        try expect(d >= 215.0 and d <= 230.0);
        try expect(p1.x < foe_p.x);
    }
}

// ------------------------------------------------------------------- fiora 甄

test "fiora: Q hits vital and refunds CD; E slows then crits; W parries damage & stuns" {
    const g = try duel(.fiora);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(50, 53));
    const fpos = g.w.get(foe, .pos).?.p;

    // Passive vital exists & Q refunds 40% CD on hit.
    try expect(h.kit.fiora.vital_dst.eql(foe));
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fpos } });
    run(g, 0.35);
    try expect(h.cd[0] < data.hero(.fiora).abilities[0].cooldown(5, g.w.get(g.player, .stats).?.*));

    // E slow on hit 1, guaranteed crit on hit 2.
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fpos } });
    combat.launch(g, g.player, foe);
    run(g, 0.05);
    try expect(g.w.get(foe, .buffs).?.has(.slow));
    const hp_pre = g.w.get(foe, .health).?.hp;
    combat.launch(g, g.player, foe);
    run(g, 0.05);
    try expect(hp_pre - g.w.get(foe, .health).?.hp > g.w.get(g.player, .stats).?.ad * 1.2);

    // W blocks incoming stun & damage, then stuns back after 0.75s.
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = g.w.get(foe, .pos).?.p } });
    const my_hp0 = g.w.get(g.player, .health).?.hp;
    g.hit(.{ .src = foe, .dst = g.player, .amount = 500, .dtype = .physical });
    try expect(game.kits.onIncomingCc(g, g.player, .stun));
    run(g, 0.05);
    try expect(g.w.get(g.player, .health).?.hp >= my_hp0);
    run(g, 0.80);
    try expect(g.w.get(foe, .buffs).?.has(.stun));
}

test "fiora: R four vitals popped spawns heal zone" {
    const g = try duel(.fiora);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(49, 53));
    g.w.get(foe, .buffs).?.add(.{ .kind = .root, .time = 10 });
    const fp = g.w.get(foe, .pos).?.p;
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = fp } });
    run(g, 0.20);
    try expect(h.kit.fiora.r_mask == 0b1111);

    // Wait 5s (> old 4s window) while R is still active (8s total), then pop all 4 vitals.
    run(g, 5.0);
    try expect(h.kit.fiora.r_t > 0);
    for ([_]Vec2{ .{ .x = 120, .y = 0 }, .{ .x = 0, .y = 120 }, .{ .x = -120, .y = 0 }, .{ .x = 0, .y = -120 } }) |off| {
        g.teleport(g.player, fp.add(off));
        g.tick();
        combat.launch(g, g.player, foe);
        run(g, 0.05);
    }
    try expect(h.kit.fiora.zone_t > 1.0);
}

test "fiora: Q deals damage and refunds CD only when dash finishes, snaps face to target, and skips on interrupt" {
    // A. Damage and CD refund occur only on dash completion, and caster turns toward target behind end point.
    {
        const g = try duel(.fiora);
        defer g.destroy();
        const h = g.w.get(g.player, .hero).?;
        const foe = put(g, 0, at(48.5, 53));
        g.w.get(foe, .buffs).?.add(.{ .kind = .root, .time = 10 });
        const full_cd = data.hero(.fiora).abilities[0].cooldown(5, g.w.get(g.player, .stats).?.*);
        const hp0 = g.w.get(foe, .health).?.hp;
        const foe_p = g.w.get(foe, .pos).?.p;

        g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(51, 53) } });
        run(g, 0.15);
        try expect(g.w.get(g.player, .mover).?.dash_t > 0);
        try expect(g.w.get(foe, .health).?.hp == hp0);
        try expect(h.cd[0] > full_cd * 0.8);

        run(g, 0.25);
        try expect(g.w.get(g.player, .mover).?.dash_t == 0);
        try expect(g.w.get(foe, .health).?.hp < hp0 - 50.0);
        try expect(h.cd[0] < full_cd * 0.7);
        const pos = g.w.get(g.player, .pos).?;
        try expect(@abs(math.lerpAngle(0, pos.face - foe_p.sub(pos.p).angle(), 1)) < 0.1);
    }

    // B. Hard CC interrupt mid-dash cancels Q impact damage and refund.
    {
        const g = try duel(.fiora);
        defer g.destroy();
        const h = g.w.get(g.player, .hero).?;
        const foe = put(g, 0, at(50, 53));
        g.w.get(foe, .buffs).?.add(.{ .kind = .root, .time = 10 });
        const full_cd = data.hero(.fiora).abilities[0].cooldown(5, g.w.get(g.player, .stats).?.*);
        const hp0 = g.w.get(foe, .health).?.hp;

        g.command(g.player, .{ .cast = .{ .slot = 0, .at = g.w.get(foe, .pos).?.p } });
        run(g, 0.14);
        try expect(g.w.get(g.player, .mover).?.dash_t > 0);
        g.w.get(g.player, .buffs).?.add(.{ .kind = .knockup, .time = 0.5 });
        run(g, 0.30);
        try expect(g.w.get(foe, .health).?.hp == hp0);
        try expect(h.cd[0] > full_cd * 0.7);
    }
}

test "fiora: Q only triggers vital from vital side, not opposite or adjacent side" {
    const g = try duel(.fiora);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(50, 53));
    g.w.get(foe, .buffs).?.add(.{ .kind = .root, .time = 10 });
    h.kit.fiora.vital_dst = foe;
    h.kit.fiora.vital_dir = 0; // East (+x)
    h.kit.fiora.vital_t = 4.0;
    const full_cd = data.hero(.fiora).abilities[0].cooldown(5, g.w.get(g.player, .stats).?.*);
    const my_hp = g.w.get(g.player, .health).?;
    my_hp.hp -= 200;

    // Opposite side (West): Q hits target and refunds CD, but does not pop vital.
    const hp_w0 = my_hp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(48.5, 53) } });
    run(g, 0.35);
    try expect(h.cd[0] < full_cd * 0.7);
    try expect(h.kit.fiora.vital_dir == 0);
    try expect(!g.w.get(g.player, .buffs).?.has(.ms));
    try expect(my_hp.hp < hp_w0 + 15.0);

    // Adjacent side (North): does not pop East vital.
    h.cd[0] = 0;
    g.teleport(g.player, at(50, 56));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(50, 54.5) } });
    run(g, 0.35);
    try expect(h.kit.fiora.vital_dir == 0);
    try expect(!g.w.get(g.player, .buffs).?.has(.ms));

    // Vital side (East): pops vital, heals, grants MS, and doubles Q damage.
    h.cd[0] = 0;
    g.teleport(g.player, at(48.5, 53));
    g.tick();
    const hp_e0 = my_hp.hp;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(51.5, 53) } });
    run(g, 0.35);
    try expect(h.kit.fiora.vital_dir == 1);
    try expect(g.w.get(g.player, .buffs).?.has(.ms));
    try expect(my_hp.hp > hp_e0 + 40.0);
    try expect(foe_hp0 - g.w.get(foe, .health).?.hp > 3000.0);
}

test "fiora: R Q only pops active vital on landing side and does not fall through to passive" {
    const g = try duel(.fiora);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(50, 53));
    g.w.get(foe, .buffs).?.add(.{ .kind = .root, .time = 10 });
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = g.w.get(foe, .pos).?.p } });
    run(g, 0.20);

    // Clear East (side 0) while leaving passive vital on East; landing on East must not pop R or passive.
    h.kit.fiora.r_mask = 0b1110;
    h.kit.fiora.vital_dst = foe;
    h.kit.fiora.vital_dir = 0;

    g.teleport(g.player, at(52.5, 53));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(51.2, 53) } });
    run(g, 0.35);
    try expect(h.kit.fiora.r_mask == 0b1110);
    try expect(h.kit.fiora.vital_dir == 0);

    // Landing on North (side 1) pops R side 1 (0b1110 -> 0b1100).
    h.cd[0] = 0;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(50, 54.2) } });
    run(g, 0.35);
    try expect(h.kit.fiora.r_mask == 0b1100);
}

test "fiora: Q prioritizes hero only when vital is reachable from landing point" {
    const g = try duel(.fiora);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe_a = put(g, 0, at(50, 53));
    const foe_b = put(g, 1, at(51.4, 53));
    g.w.get(foe_a, .buffs).?.add(.{ .kind = .root, .time = 10 });
    g.w.get(foe_b, .buffs).?.add(.{ .kind = .root, .time = 10 });

    // Case A: vital on West of foe_a (unreachable from landing at East of foe_a), so nearer foe_b is hit.
    h.kit.fiora.vital_dst = foe_a;
    h.kit.fiora.vital_dir = 2;
    h.kit.fiora.vital_t = 4.0;
    g.teleport(g.player, at(52.5, 53));
    g.tick();
    const hp_a0 = g.w.get(foe_a, .health).?.hp;
    const hp_b0 = g.w.get(foe_b, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(50.8, 53) } });
    run(g, 0.35);
    try expect(g.w.get(foe_b, .health).?.hp < hp_b0);
    try expect(g.w.get(foe_a, .health).?.hp == hp_a0);

    // Case B: vital on East of foe_a (reachable from landing), so foe_a is prioritized over nearer foe_b.
    h.cd[0] = 0;
    h.kit.fiora.vital_dst = foe_a;
    h.kit.fiora.vital_dir = 0;
    h.kit.fiora.vital_t = 4.0;
    g.w.get(foe_b, .health).?.hp = g.w.get(foe_b, .health).?.max;
    g.teleport(g.player, at(52.5, 53));
    g.tick();
    const hp_a1 = g.w.get(foe_a, .health).?.hp;
    const hp_b1 = g.w.get(foe_b, .health).?.hp;
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = at(50.8, 53) } });
    run(g, 0.35);
    try expect(g.w.get(foe_a, .health).?.hp < hp_a1);
    try expect(g.w.get(foe_b, .health).?.hp == hp_b1);
    try expect(h.kit.fiora.vital_dir == 1);
}

// ------------------------------------------------------------------ irelia 翎

test "irelia: passive stacks, E stun marks target, Q consumes mark & resets CD, R spawns cage" {
    const g = try duel(.irelia);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(51, 53));
    const fp = g.w.get(foe, .pos).?.p;

    // E1 + E2 line stun & mark.
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fp.add(.{ .x = -150, .y = 0 }) } });
    run(g, 0.30);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fp.add(.{ .x = 150, .y = 0 }) } });
    run(g, 0.20);
    try expect(g.w.get(foe, .buffs).?.has(.stun));
    try expect(h.kit.irelia.stacks >= 1);

    // Q consumes mark and resets cooldown.
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
    run(g, 0.45);
    try expect(h.cd[0] == 0);
    try expect(h.kit.irelia.stacks >= 2);

    // W hold mitigates incoming damage.
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
    run(g, 0.10);
    try expect(game.kits.damageMult(g, g.player, .physical) <= 0.55);
    run(g, 0.15);
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
    run(g, 0.20);
    try expect(h.kit.irelia.w_t == 0);

    // R spawns cage on enemy hero hit.
    g.teleport(g.player, fp.add(.{ .x = -350, .y = 0 }));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = fp } });
    run(g, 0.60);
    try expect(h.kit.irelia.cage_t > 1.0);
    try expect(h.kit.irelia.stacks == data.irelia.stack_cap);
}

// ------------------------------------------------------------------- camille 弦

test "camille: Q2 delayed converts to true damage; W outer heals; R cage blocks blink" {
    const g = try duel(.camille);
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(49, 53));
    const fp = g.w.get(foe, .pos).?.p;

    // Q1 -> wait 0.85s -> Q2 -> launch basic deals physical + true damage.
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
    combat.launch(g, g.player, foe);
    run(g, 0.85);
    try expect(h.kit.camille.q_stage == 2);
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = fp } });
    try expect(h.kit.camille.q_ready);
    combat.launch(g, g.player, foe);
    g.events.clearRetainingCapacity();
    g.tick();
    var saw_true = false;
    for (g.events.items) |ev| if (ev == .damage and ev.damage.dtype == .true_damage) {
        saw_true = true;
    };
    try expect(saw_true);

    // W outer edge heals & slows.
    g.w.get(g.player, .health).?.hp = 600;
    g.teleport(g.player, fp.add(.{ .x = -450, .y = 0 }));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = fp } });
    run(g, 0.35);
    try expect(g.w.get(foe, .buffs).?.has(.slow));
    try expect(g.w.get(g.player, .health).?.hp > 600);

    // R cage clamps blink inside 450 units.
    g.teleport(g.player, fp.add(.{ .x = -250, .y = 0 }));
    g.tick();
    g.command(g.player, .{ .cast = .{ .slot = 3, .at = fp } });
    run(g, 0.45);
    try expect(h.kit.camille.r_arena_t > 2.0);
    g.command(g.player, .{ .blink = fp.add(.{ .x = 1000, .y = 0 }) });
    _ = g.command(foe, .{ .blink = fp.add(.{ .x = 1200, .y = 0 }) });
    try expect(g.w.get(foe, .pos).?.p.dist(h.kit.camille.r_center) <= data.camille.r_arena_r + 1.0);
}

test "camille: moves during W windup with locked cone angle and hits from new position" {
    const g = try duel(.camille);
    defer g.destroy();
    const pos = g.w.get(g.player, .pos).?;
    const start_p = pos.p;
    // Place foe just outside initial east cone (atan2(250, 400) = 0.559 > 0.55 rad),
    // but well inside the outer cone once Camille walks north during windup.
    const foe = put(g, 0, start_p.add(.{ .x = 400, .y = 250 }));

    g.command(g.player, .{ .cast = .{ .slot = 1, .at = start_p.add(.{ .x = 400, .y = 0 }) } });
    const w_face = pos.face;
    g.command(g.player, .{ .move = start_p.add(.{ .x = 0, .y = 500 }) });

    run(g, 0.12);
    try expect(pos.p.y > start_p.y + 10.0);
    try expect(@abs(pos.face - w_face) < 1e-4);

    g.events.clearRetainingCapacity();
    run(g, 0.25);
    var saw_w_area = false;
    var w_dir: f32 = 0;
    var w_p: Vec2 = .{};
    for (g.events.items) |ev| if (ev == .area and ev.area.a.style == .camille_w) {
        saw_w_area = true;
        w_dir = ev.area.dir;
        w_p = ev.area.p;
    };
    try expect(saw_w_area);
    try expect(@abs(w_dir - w_face) < 1e-4);
    try expect(w_p.y > start_p.y + 10.0);
    try expect(g.w.get(foe, .buffs).?.has(.slow));
}
