const std = @import("std");
const game = @import("sim/game.zig");
const rep = @import("net/rep.zig");
const math = @import("math");
const data = game.data;
const Game = game.Game;
const Vec2 = math.Vec2;
const expect = std.testing.expect;
const approx = std.testing.expectApproxEqAbs;

fn at(x: f32, y: f32) Vec2 {
    return .{ .x = 7000 + (x - 53) * 100, .y = 7000 + (y - 53) * 100 };
}

fn run(g: *Game, seconds: f32) void {
    const end = g.time + seconds;
    while (g.time < end and g.winner == null) g.tick();
}

fn duel() !*Game {
    const g = try Game.create(std.testing.allocator, .{ .player = .irelia, .sandbox = true });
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

fn hp(g: *Game, e: game.Entity) f32 {
    return g.w.get(e, .health).?.hp;
}

fn hasMark(h: *const game.comp.Hero, dst: game.Entity) bool {
    for (h.kit.irelia.mark_dst, h.kit.irelia.mark_t) |md, mt| {
        if (mt > 0 and md.eql(dst)) return true;
    }
    return false;
}

test "irelia: E2 arms convergence delay without instant damage, stun, or mark" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(51, 53));
    const fp = g.w.get(foe, .pos).?.p;
    const p1 = fp.add(.{ .x = -150, .y = 0 });
    const p2 = fp.add(.{ .x = 150, .y = 0 });
    const hp0 = hp(g, foe);

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = p1 } });
    run(g, 0.28);
    try expect(h.kit.irelia.e1_t > 0);
    try expect(h.kit.irelia.e_snap_t == 0);

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = p2 } });
    run(g, 0.12);
    try expect(h.kit.irelia.e1_t == 0);
    try expect(h.kit.irelia.e_snap_t > 0);
    try expect(hp(g, foe) == hp0);
    try expect(!g.w.get(foe, .buffs).?.has(.stun));
    try expect(!hasMark(h, foe));
    try expect(h.kit.irelia.stacks == 0);
    try expect(!game.kits.canCast(g, g.player, h, 2, fp));
}

test "irelia: target moving out of E line during convergence delay avoids damage, stun, and mark" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(51, 53));
    while (g.w.get(foe, .hero).?.level < data.max_level) g.giveXp(foe, 1000);
    g.tick();
    const fp = g.w.get(foe, .pos).?.p;
    const hp0 = hp(g, foe);

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fp.add(.{ .x = -150, .y = 0 }) } });
    run(g, 0.28);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fp.add(.{ .x = 150, .y = 0 }) } });
    run(g, 0.12);
    try expect(h.kit.irelia.e_snap_t > 0);
    try expect(hp(g, foe) == hp0);

    g.command(foe, .{ .blink = fp.add(.{ .x = 0, .y = 320 }) });
    run(g, 0.30);
    try expect(h.kit.irelia.e_snap_t == 0);
    try expect(hp(g, foe) == hp0);
    try expect(!g.w.get(foe, .buffs).?.has(.stun));
    try expect(!hasMark(h, foe));
    try expect(h.kit.irelia.stacks == 0);
}

test "irelia: target staying on E line when delay expires takes damage, stun, and mark" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(51, 53));
    while (g.w.get(foe, .hero).?.level < data.max_level) g.giveXp(foe, 1000);
    g.tick();
    const fp = g.w.get(foe, .pos).?.p;
    const hp0 = hp(g, foe);

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fp.add(.{ .x = -150, .y = 0 }) } });
    run(g, 0.28);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fp.add(.{ .x = 150, .y = 0 }) } });
    run(g, 0.20);
    try expect(h.kit.irelia.e_snap_t > 0);
    try expect(hp(g, foe) == hp0);
    try expect(!g.w.get(foe, .buffs).?.has(.stun));
    try expect(!hasMark(h, foe));

    g.events.clearRetainingCapacity();
    run(g, 0.20);
    try expect(h.kit.irelia.e_snap_t == 0);
    try expect(hp(g, foe) < hp0 - 50.0);
    try expect(g.w.get(foe, .buffs).?.has(.stun));
    try expect(hasMark(h, foe));
    try expect(h.kit.irelia.stacks == 1);

    var saw_snap_event = false;
    for (g.events.items) |ev| {
        if (ev == .kit and ev.kit.tag == .irelia_e and ev.kit.seg == 2) saw_snap_event = true;
    }
    try expect(saw_snap_event);

    h.cd[2] = 0;
    try expect(game.kits.canCast(g, g.player, h, 2, fp));
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fp } });
    run(g, 0.12);
    try expect(h.kit.irelia.e1_t > 3.0);
}

test "irelia: E1 expiry cancels without snap" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(51, 53));
    while (g.w.get(foe, .hero).?.level < data.max_level) g.giveXp(foe, 1000);
    g.tick();
    const fp = g.w.get(foe, .pos).?.p;
    const hp0 = hp(g, foe);

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fp } });
    run(g, 4.25);
    try expect(h.kit.irelia.e1_t == 0);
    try expect(h.kit.irelia.e_snap_t == 0);
    try expect(h.cd[2] > 5.0);
    try expect(hp(g, foe) == hp0);
    try expect(!g.w.get(foe, .buffs).?.has(.stun));
}

test "irelia: caster death while E armed cancels pending snap" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(51, 53));
    while (g.w.get(foe, .hero).?.level < data.max_level) g.giveXp(foe, 1000);
    g.tick();
    const fp = g.w.get(foe, .pos).?.p;
    const hp0 = hp(g, foe);

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fp.add(.{ .x = -150, .y = 0 }) } });
    run(g, 0.28);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = fp.add(.{ .x = 150, .y = 0 }) } });
    run(g, 0.12);
    try expect(h.kit.irelia.e_snap_t > 0);

    g.events.clearRetainingCapacity();
    g.hit(.{ .src = .none, .dst = g.player, .amount = 1e6, .dtype = .true_damage });
    run(g, 0.35);
    try expect(!g.w.get(g.player, .unit).?.alive);
    try expect(h.kit.irelia.e_snap_t == 0);
    try expect(hp(g, foe) == hp0);
    try expect(!g.w.get(foe, .buffs).?.has(.stun));
    try expect(!hasMark(h, foe));
    for (g.events.items) |ev| {
        if (ev == .kit and ev.kit.tag == .irelia_e and ev.kit.seg == 2) return error.UnexpectedSnapEvent;
        if (ev == .damage and ev.damage.style == .irelia_e) return error.UnexpectedSnapDamage;
    }
}

test "irelia: rep syncs E snap state across snapshot" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const foe = put(g, 0, at(51, 53));
    const fp = g.w.get(foe, .pos).?.p;
    const p1 = fp.add(.{ .x = -150, .y = 0 });
    const p2 = fp.add(.{ .x = 150, .y = 0 });

    g.command(g.player, .{ .cast = .{ .slot = 2, .at = p1 } });
    run(g, 0.28);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = p2 } });
    run(g, 0.12);

    const tracker = try std.testing.allocator.create(rep.Tracker);
    defer std.testing.allocator.destroy(tracker);
    tracker.* = .{};
    const frame = try std.testing.allocator.create(rep.Frame);
    defer std.testing.allocator.destroy(frame);
    frame.* = .{};
    tracker.capture(g, frame, 1, .{ .match = 0, .waiting_for = 0, .human = @splat(false) });

    const mg = try Game.create(std.testing.allocator, .{ .player = .irelia, .sandbox = true });
    defer mg.destroy();
    var mirror = rep.Mirror.init(mg, 0);
    mirror.apply(frame);

    const mh = mirror.g.w.get(mirror.g.player, .hero).?;
    try expect(mh.kit.irelia.e_snap_t > 0);
    try approx(h.kit.irelia.e1_p.x, mh.kit.irelia.e1_p.x, 0.2);
    try approx(h.kit.irelia.e2_p.x, mh.kit.irelia.e2_p.x, 0.2);
}
