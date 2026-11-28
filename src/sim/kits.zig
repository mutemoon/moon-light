//! Signature hero mechanics: everything that is not expressible as data in data.zig. Spec: docs/heroes.md.
const std = @import("std");
const math = @import("../math.zig");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const movement = @import("movement.zig");
pub const ash = @import("kit_ash.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const Ability = data.Ability;
const dt = types.dt;

pub const shell_time: f32 = 3;

/// Per-hero signature state, embedded in comp.Hero.
pub const State = struct {
    cracks: f32 = 0, // warden: damage stored as cracks, in hp
    shell: f32 = 0, // warden: seconds until the shattered shell flies back
    ash: ash.State = .{},
};

/// Cracks a warden can hold.
pub fn crackCap(max_hp: f32) f32 {
    return max_hp * 0.4;
}
/// 0..1, drives the glowing seams on the model.
pub fn crackFraction(h: *const comp.Hero, max_hp: f32) f32 {
    if (h.kit.shell > 0) return 0.5; // pressure has vented; the rest is in the orbiting sherds
    return std.math.clamp(h.kit.cracks / crackCap(max_hp), 0, 1);
}

pub fn tick(g: *Game) void {
    var q = g.w.query(&.{ .hero, .unit, .health });
    while (q.next()) |r| {
        const h = r.get(.hero);
        const hp = r.get(.health);
        const k = &h.kit;
        if (!r.get(.unit).alive) {
            k.* = .{ .ash = .{ .stacks = k.ash.stacks } };
            continue;
        }
        if (h.kind == .ash) {
            ash.tick(g, r.e, h);
            continue;
        }
        if (g.time - hp.last_hit > 5) k.cracks = @max(0, k.cracks - hp.max * 0.06 * dt);
        if (k.shell > 0) {
            k.shell -= dt;
            if (k.shell <= 0) reassemble(g, r.e);
        }
    }
}

pub fn onHurt(h: *comp.Hero, max_hp: f32, dealt: f32) void {
    h.kit.cracks = @min(crackCap(max_hp), h.kit.cracks + dealt * 0.4);
}

/// Extra flat damage from the signature resource.
pub fn bonusDamage(h: *const comp.Hero, a: *const Ability) f32 {
    return switch (a.style) {
        .cleave => h.kit.cracks * 0.25,
        .sunder => h.kit.cracks * 0.6,
        else => 0,
    };
}

/// Handles a cast the generic path must not: R re-presses while drawing, anything while perched, E without a wall.
/// True when the press was consumed (or refused) here.
pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (h.kind != .ash) return false;
    if (h.kit.ash.phase == .draw and slot == 3) {
        ash.plant(g, e, cursor);
        return true;
    }
    if (h.kit.ash.phase == .vault and h.kit.ash.t > 0 and slot == 2) {
        ash.vaultRelease(g, e, cursor);
        return true;
    }
    if (ash.busy(h)) return true;
    if (slot == 2 and abilities.ready(h, 2)) {
        const a = &data.hero(h.kind).abilities[2];
        if (ash.wallAhead(g, g.w.get(e, .pos).?.p, cursor, a.range) == null) return true;
    }
    return false;
}

/// Kit-coded abilities, fired when the windup ends.
pub fn special(g: *Game, e: Entity, a: *const Ability, dmg: f32, cursor: Vec2) void {
    switch (a.style) {
        .sunder => sunder(g, e, a, dmg),
        .whet => ash.whet(g, e, a, dmg),
        .whirl => ash.whirl(g, e, a),
        .vault => ash.vaultBegin(g, e, cursor),
        .grove => ash.groveBegin(g, e, cursor),
        else => unreachable,
    }
}

/// Shield granted on top of the base; spends all cracks.
pub fn mend(h: *comp.Hero) f32 {
    const v = h.kit.cracks;
    h.kit.cracks = 0;
    return v;
}

/// Shove a unit away from (`amount` > 0) or toward `c`. Structures never move.
pub fn displace(g: *Game, dst: Entity, c: Vec2, amount: f32) void {
    if (amount == 0) return;
    const m = g.w.get(dst, .mover) orelse return;
    if (m.dash_t > 0) return;
    const p = g.w.get(dst, .pos).?.p;
    const d = p.sub(c);
    const l = d.len();
    const dir = if (l < 5) Vec2.init(1, 0) else d.mul(1 / l);
    var step = if (amount < 0) -@min(-amount, @max(0, l - 60)) else amount;
    while (@abs(step) > 30 and !g.nav.walkable(p.add(dir.mul(step)))) step *= 0.75;
    if (@abs(step) > 30) movement.dashTo(m, p, p.add(dir.mul(step)), 1500, 255);
}

/// R: burst the shell outward; it comes back `shell_time` later.
pub fn sunder(g: *Game, e: Entity, a: *const Ability, dmg: f32) void {
    const h = g.w.get(e, .hero).?;
    const p = g.w.get(e, .pos).?.p;
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = a.radius, .a = a, .src = e } });
    abilities.circle(g, e, g.w.get(e, .unit).?.team, p, a.radius, a, dmg, 0);
    h.kit.shell = shell_time;
    g.w.get(e, .buffs).?.add(.{ .kind = .ms, .value = 0.25, .time = shell_time });
}

fn reassemble(g: *Game, e: Entity) void {
    const h = g.w.get(e, .hero).?;
    const hp = g.w.get(e, .health).?;
    const a = &data.hero(h.kind).abilities[3];
    const p = g.w.get(e, .pos).?.p;
    h.kit.shell = 0;
    var heroes: f32 = 0;
    for (g.heroes[1 - g.w.get(e, .unit).?.team]) |x| if (g.aliveUnit(x) != null and g.w.get(x, .pos).?.p.dist(p) < a.radius + 60) {
        heroes += 1;
    };
    abilities.circle(g, e, g.w.get(e, .unit).?.team, p, a.radius, a, a.damage(h.rank[3], g.w.get(e, .stats).?.*) * 0.5, -250);
    hp.hp = @min(hp.max, hp.hp + h.kit.cracks * 0.5 + hp.max * 0.06 * heroes);
    h.kit.cracks = 0;
    g.emit(.{ .kit = .{ .src = e, .tag = .reassemble, .p = p } });
}
