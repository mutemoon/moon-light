//! Data-driven casting plus the shared effect primitives.
const std = @import("std");
const math = @import("math");
const data = @import("data.zig");
const comp = @import("components.zig");
const game = @import("game.zig");
const types = @import("types.zig");
const movement = @import("movement.zig");
const kits = @import("kits.zig");
const items = @import("items.zig");
const effect = @import("effect.zig");
const spellbook = @import("spellbook.zig");
const kit_api = @import("kit_api.zig");
const Vec2 = math.Vec2;
const Game = game.Game;
const Entity = types.Entity;
const Ability = data.Ability;

pub fn maxRank(slot: u8) u8 {
    return if (slot == 3) 3 else 5;
}

pub fn canLevel(h: *const comp.Hero, slot: u8) bool {
    if (slot > 3 or h.points == 0 or h.rank[slot] >= maxRank(slot)) return false;
    const next = h.rank[slot] + 1;
    const need: u8 = if (slot == 3) 1 + 5 * next else 2 * next - 1;
    return h.level >= need;
}

pub fn levelUp(h: *comp.Hero, slot: u8) void {
    if (!canLevel(h, slot)) return;
    h.rank[slot] += 1;
    h.points -= 1;
}

pub fn ready(h: *const comp.Hero, slot: u8) bool {
    if (slot >= 4) return false;
    const sp = spellbook.resolveSlot(h, slot);
    const rank_ok = if (sp.is_override) sp.rank > 0 else h.rank[slot] > 0;
    const charge_ok = h.spell.charges[slot].max <= 1 or h.spell.charges[slot].charges > 0;
    return rank_ok and charge_ok and h.cd[slot] <= 0 and h.mp >= kits.manaCost(h, slot);
}

/// Start an ability: pay, face, wind up. `resolve` fires when the windup ends.
pub fn cast(g: *Game, e: Entity, slot: u8, cursor: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    if (slot > 3) return;
    const b = g.w.get(e, .buffs).?;
    if (b.has(.stasis) or (effect.blocksCast(b) and !b.has(.stun))) return;
    if (kits.intercept(g, e, h, slot, cursor)) {
        items.onCast(h, slot);
        return;
    }
    if (!ready(h, slot)) return;
    if (!kits.canCast(g, e, h, slot, cursor)) return;
    const m = g.w.get(e, .mover).?;
    if (h.cast_lock > 0 or (m.dash_t > 0 and !kits.canCastDuringDash(h, slot))) {
        h.queued = .{ .slot = slot, .at = cursor, .until = g.time + 0.35 };
        return;
    }
    const sp = spellbook.resolveSlot(h, slot);
    const a = sp.def;
    if (effect.blocksCast(b)) return;
    if (a.kind == .dash and effect.blocksDash(b)) return;
    if (!spellbook.consumeCharge(h, slot)) return;
    const pos = g.w.get(e, .pos).?;
    var st = g.w.get(e, .stats).?.*;
    st.haste += items.extraAbilityHaste(h, slot);
    h.queued = null;
    g.w.get(e, .unit).?.reveal = 1.2;
    h.mp -= kits.manaCost(h, slot);
    h.cd[slot] = a.cooldown(sp.rank, st);
    h.cd_max[slot] = h.cd[slot];
    h.recall = 0;
    if (a.kind != .self_buff and cursor.sub(pos.p).len() > 1e-3) {
        pos.face = cursor.sub(pos.p).angle();
    }
    g.w.get(e, .attack).?.windup = 0;
    h.cast = .{
        .slot = slot,
        .t = a.windup,
        .at = cursor,
        .owner_kind = sp.owner_kind,
        .origin_slot = sp.origin_slot,
        .rank = sp.rank,
        .is_override = sp.is_override,
        .convert_ad_to_ap = sp.convert_ad_to_ap,
        .form = h.spell.form,
        .cast_variant = 0,
    };
    kits.onAbilityCast(g, e, h, slot);
    items.onCast(h, slot);
    const windup = kits.castWindup(h, slot) orelse a.windup;
    const cv = kits.castVariant(h, slot);
    h.cast.t = windup;
    h.cast.cast_variant = cv;
    h.cast_lock = windup + a.recover;
    g.emit(.{ .cast = .{ .src = e, .slot = slot, .p = pos.p, .dir = pos.face, .a = a, .variant = cv } });
    if (windup <= 0) resolve(g, e);
}

pub fn castSystem(g: *Game) void {
    var q = g.w.query(&.{ .hero, .unit, .buffs });
    while (q.next()) |r| {
        const h = r.get(.hero);
        if (h.cast.slot < 4) {
            // Hard/cast-blocking CC or death during the windup eats the cast.
            if (!r.get(.unit).alive or effect.blocksCast(r.get(.buffs))) {
                h.cast = .{};
                h.cast_lock = 0;
                g.emit(.{ .cancel = .{ .src = r.e } });
                continue;
            }
            h.cast.t -= types.dt;
            if (h.cast.t <= 0) resolve(g, r.e);
        } else if (h.queued) |k| {
            if (h.cast_lock > 0) continue;
            h.queued = null;
            if (g.time <= k.until) cast(g, r.e, k.slot, k.at);
        }
    }
}

fn resolvedFromCast(c: comp.Cast) spellbook.ResolvedSpell {
    const def_owner = data.hero(c.owner_kind);
    const os: u8 = if (c.origin_slot < 4) c.origin_slot else c.slot;
    const a: *const Ability = if (c.form == 1 and !c.is_override and def_owner.alt_abilities != null)
        &def_owner.alt_abilities.?[os]
    else
        &def_owner.abilities[os];
    return .{
        .def = a,
        .owner_kind = c.owner_kind,
        .origin_slot = os,
        .rank = c.rank,
        .is_override = c.is_override,
        .convert_ad_to_ap = c.convert_ad_to_ap,
    };
}

fn resolve(g: *Game, e: Entity) void {
    const h = g.w.get(e, .hero).?;
    const c = h.cast;
    const slot = c.slot;
    const cursor = c.at;
    h.cast = .{};
    const sp = resolvedFromCast(c);
    const a = sp.def;
    const b = g.w.get(e, .buffs).?;
    const m = g.w.get(e, .mover).?;
    const pos = g.w.get(e, .pos).?;
    const u = g.w.get(e, .unit).?;
    const st = g.w.get(e, .stats).?.*;
    const rank = sp.rank;
    const dmg = spellbook.computeDamage(sp, st) + kits.bonusDamage(h, a);
    const to = cursor.sub(pos.p);
    const dir = to.norm();
    const push = a.push;
    g.emit(.{ .release = .{ .src = e, .slot = slot, .p = pos.p, .dir = pos.face, .a = a, .variant = c.cast_variant } });
    switch (a.kind) {
        .special => kits.specialCtx(.{ .g = g, .e = e, .h = h, .slot = slot, .spell = sp, .dmg = dmg, .cursor = cursor, .stats = st }),
        .bolt => {
            const start = pos.p.add(dir.mul(u.radius));
            _ = g.w.spawnWith(.{
                .pos = comp.Position{ .p = start, .prev = start, .face = dir.angle() },
                .proj = comp.Projectile{
                    .src = e,
                    .team = u.team,
                    .speed = a.speed,
                    .dmg = dmg,
                    .dtype = a.dtype,
                    .flags = .{ .ability = true },
                    .dir = dir,
                    .left = a.range,
                    .max_range = a.range,
                    .width = a.radius,
                    .pierce = a.pierce,
                    .explode = a.explode,
                    .ability = a,
                    .color = a.color,
                    .size = 40,
                    .push = push,
                    .origin_src = e,
                },
            });
        },
        .cone => {
            g.emit(.{ .area = .{ .p = pos.p, .dir = dir.angle(), .radius = a.range, .a = a, .src = e } });
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                if (!g.targetable(r.e, u.team) or r.get(.unit).kind.structure()) continue;
                const d = r.get(.pos).p.sub(pos.p);
                if (d.len() > a.range + r.get(.unit).radius) continue;
                if (d.len() > 80 and @abs(math.lerpAngle(0, d.angle() - dir.angle(), 1)) > a.radius) continue;
                strike(g, e, r.e, a, dmg);
            }
        },
        .nova => {
            g.emit(.{ .area = .{ .p = pos.p, .dir = pos.face, .radius = a.radius, .a = a, .src = e, .push = push } });
            circle(g, e, u.team, pos.p, a.radius, a, dmg, push);
        },
        .zone => {
            const p = pos.p.add(dir.mul(@min(to.len(), a.range)));
            _ = g.w.spawnWith(.{
                .pos = comp.Position{ .p = p, .prev = p },
                .zone = comp.Zone{ .src = e, .team = u.team, .ability = a, .dmg = dmg, .delay = a.delay, .total_delay = a.delay, .ticks = a.ticks, .push = push },
            });
        },
        .dash => {
            var l = @min(to.len(), a.range);
            while (l > 50 and !g.nav.walkable(pos.p.add(dir.mul(l)))) l -= 25;
            movement.dashTo(m, pos.p, pos.p.add(dir.mul(l)), a.speed, slot);
            if (a.buff_dur > 0 and a.ms_pct > 0) b.add(.{ .kind = .ms, .value = a.ms_pct, .time = a.buff_dur });
        },
        .self_buff => {
            const k: f32 = @floatFromInt(rank -| 1);
            var s = a.buff;
            s.addScaled(a.buff_per, k);
            b.add(.{ .kind = .stats, .stats = s, .time = a.buff_dur });
            if (a.ms_pct > 0) b.add(.{ .kind = .ms, .value = a.ms_pct, .time = a.buff_dur });
            var sh = a.shield + a.shield_per * k;
            if (a.style == .mend) sh += kits.mend(h);
            if (sh > 0) b.add(.{ .kind = .shield, .value = sh + st.hp * 0.04, .time = a.buff_dur });
        },
    }
    if (c.is_override) spellbook.consumeOverrideUse(g, e, h, slot);
}

pub fn dashImpact(g: *Game, e: Entity, slot: u8) void {
    const h = g.w.get(e, .hero) orelse return;
    const sp = spellbook.resolveSlot(h, slot);
    const a = sp.def;
    h.cast_lock = @max(h.cast_lock, a.recover);
    if (a.style == .fiora_q) {
        kits.fiora.onQImpact(g, e, h, a, spellbook.computeDamage(sp, g.w.get(e, .stats).?.*));
        return;
    }
    if (a.radius <= 0) return;
    const p = g.w.get(e, .pos).?.p;
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = a.radius, .a = a, .src = e } });
    circle(g, e, g.w.get(e, .unit).?.team, p, a.radius, a, spellbook.computeDamage(sp, g.w.get(e, .stats).?.*), 0);
}

/// Damage + crowd control to one target (default variant 0).
pub fn strike(g: *Game, src: Entity, dst: Entity, a: *const Ability, dmg: f32) void {
    strikeVar(g, src, dst, a, dmg, 0);
}

/// Damage + crowd control to one target with explicit VFX variant.
pub fn strikeVar(g: *Game, src: Entity, dst: Entity, a: *const Ability, dmg: f32, variant: u8) void {
    if (kits.realmIsolated(g, src, dst)) return;
    if (a.style == .irelia_r) {
        kits.irelia.onRStrike(g, src, dst, dmg);
        return;
    }
    const final_dmg = if (a.style == .aatrox_w) kits.aatrox.onWStrike(g, src, dst, dmg) else dmg;
    g.hit(.{ .src = src, .dst = dst, .amount = final_dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = a.style, .variant = variant });
    if (a.style == .aatrox_w) return;
    _ = effect.applyCc(g, src, dst, a.cc, a.cc_dur, a.cc_amt);
}

/// Abilities never damage structures.
pub fn circle(g: *Game, src: Entity, team: u8, p: Vec2, radius: f32, a: *const Ability, dmg: f32, push: f32) void {
    circleVar(g, src, team, p, radius, a, dmg, push, 0);
}

/// Circular ability hit with explicit VFX variant.
pub fn circleVar(g: *Game, src: Entity, team: u8, p: Vec2, radius: f32, a: *const Ability, dmg: f32, push: f32, variant: u8) void {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (r.get(.pos).p.dist(p) > radius + u.radius) continue;
        strikeVar(g, src, r.e, a, dmg, variant);
        kits.displace(g, r.e, p, push);
    }
}

pub fn zoneSystem(g: *Game) void {
    var q = g.w.query(&.{ .zone, .pos });
    while (q.next()) |r| {
        const z = r.get(.zone);
        z.delay -= types.dt;
        if (z.delay > 0) continue;
        const p = r.get(.pos).p;
        g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = z.ability.radius, .a = z.ability, .src = z.src, .push = z.push, .left = z.ticks - 1 } });
        circle(g, z.src, z.team, p, z.ability.radius, z.ability, z.dmg, z.push);
        z.ticks -= 1;
        if (z.ticks == 0) g.w.kill(r.e) else z.delay = z.ability.interval;
    }
}
