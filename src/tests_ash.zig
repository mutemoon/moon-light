//! 隙's kit, one test per mechanic (docs/heroes.md#ash).
const std = @import("std");
const game = @import("sim/game.zig");
const combat = @import("sim/combat.zig");
const map = @import("sim/map.zig");
const math = @import("math.zig");
const data = game.data;
const ash = game.kits.ash;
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
    const g = try Game.create(std.testing.allocator, .{ .player = .ash, .sandbox = true });
    while (g.w.get(g.player, .hero).?.level < 18) g.giveXp(g.player, 1000);
    for (0..5) |_| for (0..4) |i| g.command(g.player, .{ .level = @intCast(3 - i) });
    g.teleport(g.player, at(47, 53));
    var tq = g.w.query(&.{ .tower, .stats });
    while (tq.next()) |r| r.get(.stats).range = 0; // towers would shoot the dummies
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
fn cast(g: *Game, slot: u8, p: Vec2) void {
    g.command(g.player, .{ .cast = .{ .slot = slot, .at = p } });
}

test "ash: 落灰 grows on minion and monster kills, adds lethality, halves on death" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    for (0..7) |_| ash.onKill(h, .melee);
    for (0..3) |_| ash.onKill(h, .wolf);
    ash.onKill(h, .hero); // heroes do not count
    try expect(h.kit.ash.stacks == 10);
    g.tick();
    const base = combat.heroStats(h, g.w.get(g.player, .buffs).?);
    try std.testing.expectApproxEqAbs(10 * data.ash.stack_lethality, base.lethality, 0.01);
    for (0..400) |_| ash.onKill(h, .siege);
    try expect(h.kit.ash.stacks == data.ash.stack_cap);
    g.hit(.{ .src = g.heroes[1][0], .dst = g.player, .amount = 1e6, .dtype = .true_damage });
    g.tick();
    try expect(h.kit.ash.stacks == data.ash.stack_cap / 2);
}

test "ash: Q resets the swing and empowers it; W lands one basic attack on everyone around, spending Q once" {
    const g = try duel();
    defer g.destroy();
    const me = g.w.get(g.player, .pos).?.p;
    const a = put(g, 0, me.add(.{ .x = 180, .y = 0 }));
    const b = put(g, 1, me.add(.{ .x = -120, .y = 160 }));
    const far = put(g, 2, me.add(.{ .x = 900, .y = 0 }));
    g.w.get(g.player, .attack).?.cd = 5;
    cast(g, 0, me);
    g.tick();
    try expect(g.w.get(g.player, .attack).?.cd <= 0);
    try expect(g.w.get(g.player, .buffs).?.has(.whet));
    const h0 = [_]f32{ hp(g, a), hp(g, b), hp(g, far) };
    cast(g, 1, me);
    run(g, 0.4);
    const ad = g.w.get(g.player, .stats).?.ad;
    try expect(h0[0] - hp(g, a) > ad * 0.9); // 开刃 rides on it: more than a bare swing after armour
    try expect(h0[1] - hp(g, b) > ad * 0.9);
    try expect(hp(g, far) == h0[2]);
    try expect(!g.w.get(g.player, .buffs).?.has(.whet));
}

/// A walkable spot with a wall `gap` units due east of it.
fn nearWall(g: *Game, gap: f32) ?Vec2 {
    var y: f32 = 2000;
    while (y < 12000) : (y += 250) {
        var x: f32 = 1500;
        while (x < 12500) : (x += 25) {
            const p: Vec2 = .{ .x = x, .y = y };
            if (!g.nav.walkable(p) or !g.nav.los(p, p.add(.{ .x = gap - 60, .y = 0 }))) continue;
            if (map.wall(p.add(.{ .x = gap, .y = 0 })) and map.wall(p.add(.{ .x = gap + 60, .y = 0 }))) return p;
        }
    }
    return null;
}

test "ash: E needs a wall, clings to it, then launches inside the cone out of it" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    // Open ground: refused, no cooldown spent.
    const me = g.w.get(g.player, .pos).?.p;
    if (ash.wallAhead(g, me, me.add(.{ .x = 0, .y = 600 }), 600) == null) {
        cast(g, 2, me.add(.{ .x = 0, .y = 600 }));
        g.tick();
        try expect(h.cd[2] <= 0 and h.kit.ash.phase == .none);
    }
    const p = nearWall(g, 400) orelse return error.NoWall;
    g.teleport(g.player, p);
    g.tick();
    cast(g, 2, p.add(.{ .x = 500, .y = 0 }));
    g.tick();
    try expect(h.kit.ash.phase == .vault);
    const perch = g.w.get(g.player, .pos).?.p;
    try expect(perch.x > p.x + 250);
    const n = h.kit.ash.normal;
    // Aim straight along the wall: the launch is clamped to the cone.
    g.command(g.player, .{ .aim = perch.add(.{ .x = -n.y * 1000, .y = n.x * 1000 }) });
    run(g, data.ash.vault_perch + 0.6);
    try expect(h.kit.ash.phase == .none);
    const d = g.w.get(g.player, .pos).?.p.sub(perch);
    try expect(d.len() > 300);
    try expect(@abs(math.lerpAngle(0, d.angle() - n.angle(), 1)) < data.ash.vault_cone + 0.1);
}

test "ash: R plants three trunks, flies them in order, the last leg hits hardest, a stun on a perch ends it" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;
    const p0 = g.w.get(g.player, .pos).?.p;
    const pts = [_]Vec2{ p0.add(.{ .x = 500, .y = 0 }), p0.add(.{ .x = 500, .y = 500 }), p0.add(.{ .x = 0, .y = 500 }) };
    const on1 = put(g, 0, p0.add(.{ .x = 250, .y = 0 }));
    const on3 = put(g, 1, p0.add(.{ .x = 250, .y = 500 }));
    g.w.get(g.player, .attack).?.* = .{ .cd = 1e9 }; // only the run may hurt them
    const h1 = hp(g, on1);
    const h3 = hp(g, on3);
    cast(g, 3, pts[0]);
    try expect(h.kit.ash.phase == .draw);
    cast(g, 3, pts[1]);
    cast(g, 3, pts[2]);
    try expect(h.kit.ash.n == 4);
    run(g, 0.1);
    try expect(h.kit.ash.phase == .run and h.kit.ash.seg == 0);
    try expect(hp(g, on1) == h1); // nothing lands before the first leg is flown
    run(g, 2.0);
    try expect(h.kit.ash.phase == .none);
    try expect(g.w.get(g.player, .pos).?.p.dist(pts[2]) < 60);
    const d1 = h1 - hp(g, on1);
    const d3 = h3 - hp(g, on3);
    try expect(d1 > 0 and d3 > d1 * 1.6);

    // Stunned while crouched on the second trunk: the rest of the run is lost.
    h.cd[3] = 0;
    h.mp = 1000;
    const q0 = g.w.get(g.player, .pos).?.p;
    cast(g, 3, q0.add(.{ .x = 400, .y = 0 }));
    cast(g, 3, q0.add(.{ .x = 400, .y = -400 }));
    cast(g, 3, q0.add(.{ .x = 0, .y = -400 }));
    while (h.kit.ash.phase == .draw or h.kit.ash.seg == 0) g.tick();
    g.w.get(g.player, .buffs).?.add(.{ .kind = .stun, .time = 0.3 });
    g.tick();
    try expect(h.kit.ash.phase == .none);
    try expect(g.w.get(g.player, .pos).?.p.dist(q0.add(.{ .x = 400, .y = 0 })) < 60);
}

test "ash: Q grants decaying speed on hit; E perches on structures, releases early on E or move, and deals damage" {
    const g = try duel();
    defer g.destroy();
    const h = g.w.get(g.player, .hero).?;

    // Q hit grants decaying movement speed boost.
    const base_ms = g.w.get(g.player, .stats).?.ms;
    const foe = put(g, 0, g.w.get(g.player, .pos).?.p.add(.{ .x = 120, .y = 0 }));
    cast(g, 0, .{});
    g.command(g.player, .{ .attack = foe });
    run(g, 0.4);
    const peak_ms = g.w.get(g.player, .stats).?.ms;
    try expect(peak_ms > base_ms * 1.15);
    run(g, 0.8);
    const mid_ms = g.w.get(g.player, .stats).?.ms;
    try expect(mid_ms > base_ms and mid_ms < peak_ms);
    run(g, 1.0);
    try expect(@abs(g.w.get(g.player, .stats).?.ms - base_ms) < 0.5);

    // E perches on a structure and launches immediately on re-pressing E, dealing damage along the path.
    var tower_p: Vec2 = .{};
    var tq = g.w.query(&.{ .tower, .unit, .pos });
    while (tq.next()) |r| if (r.get(.unit).kind == .tower) {
        tower_p = r.get(.pos).p;
        break;
    };
    const start_p = tower_p.add(.{ .x = -350, .y = 0 });
    g.teleport(g.player, start_p);
    g.tick();
    cast(g, 2, tower_p);
    g.tick();
    try expect(h.kit.ash.phase == .vault and h.kit.ash.t > 0);
    const perch = g.w.get(g.player, .pos).?.p;
    const target = put(g, 1, perch.add(h.kit.ash.normal.mul(250)));
    g.w.get(g.player, .attack).?.* = .{ .cd = 1e9 };
    const hp0 = hp(g, target);
    // Re-pressing E launches immediately instead of waiting out vault_perch.
    cast(g, 2, perch.add(h.kit.ash.normal.mul(500)));
    try expect(h.kit.ash.t < 0);
    run(g, 0.5);
    try expect(h.kit.ash.phase == .none);
    try expect(hp(g, target) < hp0);

    // Right-click (move) while perched also launches immediately.
    h.cd[2] = 0;
    h.mp = 1000;
    g.teleport(g.player, start_p);
    g.tick();
    cast(g, 2, tower_p);
    g.tick();
    try expect(h.kit.ash.phase == .vault and h.kit.ash.t > 0);
    g.command(g.player, .{ .move = g.w.get(g.player, .pos).?.p.add(h.kit.ash.normal.mul(500)) });
    try expect(h.kit.ash.t < 0);
}

test "ash: empowered Q windup cannot be cancelled by move, stun, or target stepping back" {
    const g = try duel();
    defer g.destroy();
    const p0 = g.w.get(g.player, .pos).?.p;
    const foe = put(g, 0, p0.add(.{ .x = 120, .y = 0 }));
    const hp0 = hp(g, foe);
    cast(g, 0, .{});
    g.command(g.player, .{ .attack = foe });
    g.tick(); // starts windup
    try expect(g.w.get(g.player, .attack).?.windup > 0);
    // Cancel attempt: move away, stun self, and move target out of reach.
    g.command(g.player, .{ .move = p0.add(.{ .x = -400, .y = 0 }) });
    g.w.get(g.player, .buffs).?.add(.{ .kind = .stun, .time = 0.5 });
    g.teleport(foe, p0.add(.{ .x = 400, .y = 0 }));
    run(g, 0.4);
    try expect(hp(g, foe) < hp0);
    try expect(!g.w.get(g.player, .buffs).?.has(.whet));
}
