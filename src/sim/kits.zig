//! Signature hero mechanics: everything that is not expressible as data in data.zig. Spec: docs/heroes.md.
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const abilities = @import("abilities.zig");
const movement = @import("movement.zig");
pub const ash = @import("kit_ash.zig");
pub const pyre = @import("kit_pyre.zig");
pub const shard = @import("kit_shard.zig");
pub const glint = @import("kit_glint.zig");
pub const plume = @import("kit_plume.zig");
pub const cord = @import("kit_cord.zig");
pub const grit = @import("kit_grit.zig");
pub const soot = @import("kit_soot.zig");
pub const storm = @import("kit_storm.zig");
pub const brawl = @import("kit_brawl.zig");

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
    pyre: pyre.State = .{},
    shard: shard.State = .{},
    glint: glint.State = .{},
    plume: plume.State = .{},
    cord: cord.State = .{},
    grit: grit.State = .{},
    soot: soot.State = .{},
    storm: storm.State = .{},
    brawl: brawl.State = .{},
};

pub const BasicAttackMod = struct {
    bonus: f32 = 0,
    extra_phys: f32 = 0,
    magic_bonus: f32 = 0,
    force_crit: bool = false,
    crit_mult: f32 = 0,
    true_frac: f32 = 0,
    hit_style: ?data.Style = null,
};

pub fn extraRange(h: ?*const comp.Hero) f32 {
    const hero = h orelse return 0;
    return switch (hero.kind) {
        .pyre => if (hero.kit.pyre.passive_cd <= 0) data.pyre.passive_range else 0,
        .shard => shard.extraRange(hero),
        .cord => cord.extraRange(hero),
        .grit => grit.extraRange(hero),
        else => 0,
    };
}

pub fn healAmp(h: *const comp.Hero) f32 {
    return pyre.healAmp(h);
}

pub fn ghost(h: *const comp.Hero) bool {
    return h.kind == .pyre and h.kit.pyre.ult_t > 0;
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    return switch (h.kind) {
        .glint => glint.manaCost(h, slot),
        .plume => plume.manaCost(h, slot),
        .cord => cord.manaCost(h, slot),
        .grit => grit.manaCost(h, slot),
        else => data.hero(h.kind).abilities[slot].mana,
    };
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return shard.canCastDuringDash(h, slot);
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    _ = g;
    _ = e;
    _ = slot;
    shard.addStack(h);
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    switch (h.kind) {
        .ash => s.lethality += ash.lethality(&h.kit.ash),
        .pyre => pyre.stats(h, s),
        .shard => shard.stats(h, s),
        .plume => plume.stats(h, s),
        .grit => grit.stats(h, s),
        .soot => soot.stats(h, s),
        .storm => storm.stats(h, s),
        .brawl => brawl.stats(h, s),
        else => {},
    }
}

pub fn empoweredAttack(g: *const Game, e: Entity) bool {
    const h = g.w.get(e, .hero) orelse return false;
    return switch (h.kind) {
        .cord => h.kit.cord.q_ready,
        .grit => h.kit.grit.w_ready,
        .storm => h.kit.storm.q_t > 0,
        .brawl => h.kit.brawl.q_hits > 0 and h.kit.brawl.q_t > 0,
        else => false,
    };
}

pub fn modifyBasicAttack(g: *Game, e: Entity, target: Entity) BasicAttackMod {
    const h = g.w.get(e, .hero) orelse return .{};
    return switch (h.kind) {
        .ash => blk: {
            const b = ash.takeWhet(g, e);
            break :blk .{ .bonus = b, .hit_style = if (b > 0) .whet else null };
        },
        .shard => blk: {
            const tu = g.w.get(target, .unit) orelse break :blk .{};
            const st = g.w.get(e, .stats).?.*;
            const b = shard.takeBasicBonus(h, st, tu);
            break :blk .{ .bonus = b, .hit_style = if (b > 0) .shard_q else null };
        },
        .glint => glint.modifyBasicAttack(g, e, h, target),
        .plume => plume.modifyBasicAttack(h),
        .cord => cord.modifyBasicAttack(g, e, h, target),
        .grit => grit.modifyBasicAttack(g, e, h, target),
        .soot => soot.modifyBasicAttack(g, e, h),
        .storm => storm.modifyBasicAttack(g, e, h),
        .brawl => brawl.modifyBasicAttack(g, e, h, target),
        else => .{},
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    switch (h.kind) {
        .pyre => pyre.onBasicAttack(g, e, target),
        .glint => glint.onBasicAttack(g, e, target),
        .plume => plume.onBasicAttack(g, e, target),
        .cord => cord.onBasicAttack(g, e, target),
        .grit => grit.onBasicAttack(g, e, target),
        .soot => soot.onBasicAttack(g, e, target),
        .storm => storm.onBasicAttack(g, e, target),
        else => {},
    }
}

pub fn untargetable(g: *const Game, e: Entity) bool {
    if (g.w.get(e, .buffs)) |b| if (b.has(.stasis)) return true;
    const h = g.w.get(e, .hero) orelse return false;
    return cord.untargetable(h);
}

pub fn blocksDamage(g: *const Game, dst: Entity, src: Entity) bool {
    const h = g.w.get(dst, .hero) orelse return false;
    return glint.blocksDamage(h, src);
}

pub fn damageMult(g: *const Game, dst: Entity, dtype: data.DamageType) f32 {
    const h = g.w.get(dst, .hero) orelse return 1.0;
    return plume.damageMult(h, dtype);
}

pub fn onIncomingCc(g: *const Game, dst: Entity, cc: data.Cc) bool {
    const h = g.w.get(dst, .hero) orelse return false;
    return glint.onIncomingCc(h, cc);
}

pub fn realmIsolated(g: *Game, src: Entity, dst: Entity) bool {
    if (src.isNone() or dst.isNone()) return false;
    return soot.realmIsolated(g, src, dst);
}

pub fn clampPos(g: *Game, e: Entity, p: Vec2) Vec2 {
    const q = soot.clampPos(g, e, cord.clampPos(g, e, p));
    return if (g.arena_radius > 0 and g.w.has(e, .hero)) movement.clampArena(g, q) else q;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    ash.aim(g, e, p);
    cord.aim(g, e, p);
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    if (h.kind == .ash and h.kit.ash.phase == .vault and h.kit.ash.t > 0) {
        ash.vaultRelease(g, e, p);
        return true;
    }
    return cord.onMoveOrder(g, e, p);
}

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
            const st = k.ash.stacks;
            const steal_dst = k.soot.steal_dst;
            const steal_st = k.soot.steal_stats;
            k.* = .{ .ash = .{ .stacks = st }, .soot = .{ .steal_dst = steal_dst, .steal_stats = steal_st } };
            continue;
        }
        switch (h.kind) {
            .warden => {
                if (g.time - hp.last_hit > 5) k.cracks = @max(0, k.cracks - hp.max * 0.06 * dt);
                if (k.shell > 0) {
                    k.shell -= dt;
                    if (k.shell <= 0) reassemble(g, r.e);
                }
            },
            .ash => ash.tick(g, r.e, h),
            .pyre => pyre.tick(g, r.e, h),
            .shard => shard.tick(g, r.e, h),
            .glint => glint.tick(g, r.e, h),
            .plume => plume.tick(g, r.e, h),
            .cord => cord.tick(g, r.e, h),
            .grit => grit.tick(g, r.e, h),
            .soot => soot.tick(g, r.e, h),
            .storm => storm.tick(g, r.e, h),
            .brawl => brawl.tick(g, r.e, h),
        }
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    switch (h.kind) {
        .warden => h.kit.cracks = @min(crackCap(max_hp), h.kit.cracks + dealt * 0.4),
        .soot => soot.onHurt(h, max_hp, dealt, if (g.w.get(e, .health)) |hp| g.w.get(hp.last_src, .unit) else null),
        .storm => storm.onHurt(g, e, h),
        .brawl => brawl.onHurt(h, max_hp, dealt, dtype),
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dst;
    pyre.onDamageDealt(g, src, h, tu, dealt, flags);
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    ash.onKill(kh, victim_kind);
    grit.onKill(g, killer, kh, victim);
    soot.onKill(g, killer, kh, victim);
}

pub fn onDeath(g: *Game, e: Entity, h: *comp.Hero) void {
    _ = g;
    ash.onDeath(h);
    _ = e;
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    _ = victim;
    pyre.onHeroTakedown(g, killer);
}

/// Extra flat damage from the signature resource.
pub fn bonusDamage(h: *const comp.Hero, a: *const Ability) f32 {
    return switch (a.style) {
        .cleave => h.kit.cracks * 0.25,
        .sunder => h.kit.cracks * 0.6,
        else => 0,
    };
}

fn hasEnemyHeroInRange(g: *Game, e: Entity, range: f32) bool {
    const pos = g.w.get(e, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.aimable(fe, u.team) or realmIsolated(g, e, fe)) continue;
        if (g.w.get(fe, .pos).?.p.dist(pos) <= range) return true;
    }
    return false;
}

fn hasEnemyUnitInRange(g: *Game, e: Entity, range: f32) bool {
    const pos = g.w.get(e, .pos).?.p;
    const u = g.w.get(e, .unit).?;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, u.team) or realmIsolated(g, e, r.e)) continue;
        if (r.get(.pos).p.dist(pos) <= range + tu.radius) return true;
    }
    return false;
}

/// True when targeted abilities actually have a visible valid target in range (shared by abilities.cast and RL masks).
pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot >= 4) return false;
    const a = &data.hero(h.kind).abilities[slot];
    return switch (h.kind) {
        .grit, .brawl, .cord, .glint, .soot => if (slot == 3)
            hasEnemyHeroInRange(g, e, a.range)
        else if (h.kind == .cord and slot == 2 and h.kit.cord.e_wall_t <= 0)
            if (cursor) |c| ash.wallAhead(g, g.w.get(e, .pos).?.p, c, a.range) != null else true
        else
            true,
        .plume => if (slot == 0) hasEnemyUnitInRange(g, e, a.range) else true,
        .storm => if (slot == 1) hasEnemyUnitInRange(g, e, a.range) else true,
        else => true,
    };
}

/// Handles a cast the generic path must not: R re-presses while drawing, anything while perched, E without a wall.
/// True when the press was consumed (or refused) here.
pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    return switch (h.kind) {
        .pyre => pyre.intercept(g, e, h, slot, cursor),
        .shard => shard.intercept(g, e, h, slot, cursor),
        .plume => plume.intercept(g, e, h, slot, cursor),
        .cord => cord.intercept(g, e, h, slot, cursor),
        .grit => grit.intercept(g, e, h, slot, cursor),
        .soot => soot.intercept(g, e, h, slot, cursor),
        .ash => blk: {
            if (h.kit.ash.phase == .draw and slot == 3) {
                ash.plant(g, e, cursor);
                break :blk true;
            }
            if (h.kit.ash.phase == .vault and h.kit.ash.t > 0 and slot == 2) {
                ash.vaultRelease(g, e, cursor);
                break :blk true;
            }
            if (ash.busy(h)) break :blk true;
            if (slot == 2 and abilities.ready(h, 2)) {
                const a = &data.hero(h.kind).abilities[2];
                if (ash.wallAhead(g, g.w.get(e, .pos).?.p, cursor, a.range) == null) break :blk true;
            }
            break :blk false;
        },
        else => false,
    };
}

/// Kit-coded abilities, fired when the windup ends.
pub fn special(g: *Game, e: Entity, a: *const Ability, dmg: f32, cursor: Vec2) void {
    switch (a.style) {
        .sunder => sunder(g, e, a, dmg),
        .whet => ash.whet(g, e, a, dmg),
        .whirl => ash.whirl(g, e, a),
        .vault => ash.vaultBegin(g, e, cursor),
        .grove => ash.groveBegin(g, e, cursor),
        .pyre_q => pyre.castQ(g, e, a),
        .shard_q, .shard_w, .shard_e, .shard_r => shard.special(g, e, a, dmg, cursor),
        .glint_q, .glint_w, .glint_e, .glint_r => glint.special(g, e, a, dmg, cursor),
        .plume_q, .plume_w, .plume_e, .plume_r => plume.special(g, e, a, dmg, cursor),
        .cord_q, .cord_w, .cord_e, .cord_r => cord.special(g, e, a, dmg, cursor),
        .grit_q, .grit_w, .grit_e, .grit_r => grit.special(g, e, a, dmg, cursor),
        .soot_q, .soot_w, .soot_e, .soot_r => soot.special(g, e, a, dmg, cursor),
        .storm_q, .storm_w, .storm_e, .storm_r => storm.special(g, e, a, dmg, cursor),
        .brawl_q, .brawl_w, .brawl_e, .brawl_r => brawl.special(g, e, a, dmg, cursor),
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
    if (@abs(step) > 30) movement.dashTo(m, p, clampPos(g, dst, p.add(dir.mul(step))), 1500, 255);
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
