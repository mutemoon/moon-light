pub const std = @import("std");
pub const math = @import("math");
pub const style = @import("../../style.zig");
pub const Vec2 = math.Vec2;
pub const data = @import("../data.zig");
pub const comp = @import("../components.zig");
pub const game = @import("../game.zig");
pub const Game = game.Game;
pub const types = @import("../types.zig");
pub const Entity = types.Entity;
pub const dt = types.dt;
pub const abilities = @import("../abilities.zig");
pub const combat = @import("../combat.zig");
pub const items = @import("../items.zig");
pub const movement = @import("../movement.zig");
pub const kits = @import("../kits.zig");
pub const kit_api = @import("../kit_api.zig");
pub const effect = @import("../effect.zig");
pub const field = @import("../field.zig");
pub const projectile = @import("../projectile.zig");
pub const spellbook = @import("../spellbook.zig");
pub const summon = @import("../summon.zig");

pub fn unit(g: *const Game, e: Entity) ?*comp.Unit {
    return g.w.get(e, .unit);
}

pub fn hp(g: *const Game, e: Entity) ?*comp.Health {
    return g.w.get(e, .health);
}

pub fn st(g: *const Game, e: Entity) ?*data.Stats {
    return g.w.get(e, .stats);
}

pub fn buf(g: *const Game, e: Entity) ?*comp.Buffs {
    return g.w.get(e, .buffs);
}

pub fn mov(g: *const Game, e: Entity) ?*comp.Mover {
    return g.w.get(e, .mover);
}

pub fn pos(g: *const Game, e: Entity) ?*comp.Position {
    return g.w.get(e, .pos);
}

pub fn hero(g: *const Game, e: Entity) ?*comp.Hero {
    return g.w.get(e, .hero);
}

pub fn atk(g: *const Game, e: Entity) ?*comp.Attack {
    return g.w.get(e, .attack);
}

pub fn ord(g: *const Game, e: Entity) ?*comp.Order {
    return g.w.get(e, .order);
}

pub fn dyn(h: *comp.Hero) *kits.DynState {
    return &h.kit.dyn;
}

pub fn dynConst(h: *const comp.Hero) *const kits.DynState {
    return &h.kit.dyn;
}

pub fn rankIdx(rank: u8, comptime max_r: usize) usize {
    return std.math.clamp(@as(usize, rank), 1, max_r) - 1;
}

pub fn teamOf(g: *const Game, e: Entity) u8 {
    return if (unit(g, e)) |u| u.team else 255;
}

pub fn posOf(g: *const Game, e: Entity) Vec2 {
    return if (pos(g, e)) |p| p.p else .{};
}

pub fn radiusOf(g: *const Game, e: Entity) f32 {
    return if (unit(g, e)) |u| u.radius else 0;
}

pub fn statsOf(g: *const Game, e: Entity) data.Stats {
    return if (st(g, e)) |s| s.* else .{};
}

pub fn dirTo(from: Vec2, to: Vec2) Vec2 {
    return to.sub(from).norm();
}

pub fn tickDown(t: *f32, step: f32) void {
    if (t.* > 0) t.* = @max(0.0, t.* - step);
}

pub fn tickWindow(t: *f32) bool {
    if (t.* <= 0) return false;
    t.* -= dt;
    if (t.* <= 0) {
        t.* = 0;
        return true;
    }
    return false;
}

pub fn recastStep(h: *comp.Hero, slot: u8) bool {
    const cd = h.kit.dyn.recast.tick(dt) orelse return false;
    if (slot < 4) {
        h.cd[slot] = cd;
        h.cd_max[slot] = @max(1.0, cd);
    }
    return true;
}

pub fn manaLinear(rank: u8, base: f32, step: f32) f32 {
    return base + step * @as(f32, @floatFromInt(rank -| 1));
}

pub fn manaTable(rank: u8, vals: []const f32) f32 {
    if (vals.len == 0) return 0;
    return vals[std.math.clamp(@as(usize, rank), 1, vals.len) - 1];
}

pub fn abilityOf(h: *const comp.Hero, slot: u8) *const data.Ability {
    return spellbook.resolveSlot(h, slot).def;
}

pub fn slotMana(h: *const comp.Hero, slot: u8) f32 {
    return if (slot < 4) spellbook.resolveSlot(h, slot).def.mana else 0;
}

pub fn addBuff(g: *const Game, e: Entity, entry: comp.Buff) void {
    if (buf(g, e)) |b| b.add(entry);
}

pub fn addMs(g: *const Game, e: Entity, pct: f32, dur: f32, decay: bool) void {
    if (pct <= 0 or dur <= 0) return;
    addBuff(g, e, .{ .kind = .ms, .value = pct, .time = dur, .dur = if (decay) dur else 0 });
}

pub fn healUnit(g: *Game, src: Entity, dst: Entity, raw_amount: f32) f32 {
    return effect.healUnit(g, src, dst, raw_amount);
}

pub fn shieldUnit(g: *Game, dst: Entity, amount: f32, dur: f32) void {
    effect.shieldUnit(g, dst, amount, dur);
}

pub fn dashUnit(g: *Game, e: Entity, opts: effect.DashOpts) bool {
    return effect.dashUnit(g, e, opts);
}

pub fn applyCc(g: *Game, src: Entity, dst: Entity, cc: data.Cc, dur: f32, amt: f32) bool {
    return effect.applyCc(g, src, dst, cc, dur, amt);
}

pub fn displaceUnit(g: *Game, dst: Entity, origin: Vec2, amount: f32) void {
    effect.displaceUnit(g, dst, origin, amount);
}

pub fn nearestHero(g: *Game, src: Entity, center: Vec2, range: f32) Entity {
    return effect.nearestTarget(g, src, teamOf(g, src), center, range, .{ .heroes_only = true });
}

pub fn nearestEnemy(g: *Game, src: Entity, center: Vec2, range: f32) Entity {
    return effect.nearestTarget(g, src, teamOf(g, src), center, range, .{});
}

pub fn nearestAlly(g: *Game, src: Entity, team: u8, center: Vec2, range: f32, include_self: bool) Entity {
    var best: Entity = .none;
    var best_dist: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != team or u.kind.structure()) continue;
        if (!include_self and r.e.eql(src)) continue;
        if (!src.isNone() and kits.realmIsolated(g, src, r.e)) continue;
        const d = r.get(.pos).p.dist(center) - u.radius;
        if (d <= range and d < best_dist) {
            best_dist = d;
            best = r.e;
        }
    }
    return best;
}

pub const CcHit = struct {
    kind: data.Cc = .none,
    dur: f32 = 0,
    amt: f32 = 0,

    pub fn of(a: *const data.Ability) CcHit {
        return .{ .kind = a.cc, .dur = a.cc_dur, .amt = a.cc_amt };
    }
};

pub fn strikeList(g: *Game, src: Entity, targets: effect.TargetList, a: *const data.Ability, dmg: f32, cc: CcHit) u8 {
    var count: u8 = 0;
    for (targets.slice()) |dst| {
        if (kits.realmIsolated(g, src, dst)) continue;
        if (dmg > 0) g.hit(.{ .src = src, .dst = dst, .amount = dmg, .dtype = a.dtype, .flags = .{ .ability = true }, .style = a.style });
        if (cc.kind != .none and cc.dur > 0) _ = effect.applyCc(g, src, dst, cc.kind, cc.dur, cc.amt);
        count += 1;
    }
    return count;
}

pub fn circleHit(g: *Game, src: Entity, center: Vec2, radius: f32, a: *const data.Ability, dmg: f32, cc: CcHit, filter: effect.TargetFilter) u8 {
    return strikeList(g, src, effect.queryCircle(g, src, teamOf(g, src), center, radius, filter), a, dmg, cc);
}

pub fn coneHit(g: *Game, src: Entity, origin: Vec2, angle: f32, range: f32, half_angle: f32, a: *const data.Ability, dmg: f32, cc: CcHit) u8 {
    return strikeList(g, src, effect.queryCone(g, src, teamOf(g, src), origin, angle, range, half_angle, .{}), a, dmg, cc);
}

pub fn rectHit(g: *Game, src: Entity, origin: Vec2, angle: f32, length: f32, half_width: f32, a: *const data.Ability, dmg: f32, cc: CcHit) u8 {
    return strikeList(g, src, effect.queryRect(g, src, teamOf(g, src), origin, angle, length, half_width, .{}), a, dmg, cc);
}

pub const BurstArgs = struct { dir: f32 = 0, cc: CcHit = .{}, filter: effect.TargetFilter = .{}, push: f32 = 0, variant: u8 = 0 };

pub fn burstHit(g: *Game, src: Entity, center: Vec2, radius: f32, a: *const data.Ability, dmg: f32, o: BurstArgs) u8 {
    g.emit(.{ .area = .{ .p = center, .dir = o.dir, .radius = radius, .a = a, .src = src, .push = o.push, .variant = o.variant } });
    return circleHit(g, src, center, radius, a, dmg, o.cc, o.filter);
}

pub fn coneBurst(g: *Game, src: Entity, origin: Vec2, angle: f32, range: f32, half_angle: f32, a: *const data.Ability, dmg: f32, o: BurstArgs) u8 {
    g.emit(.{ .area = .{ .p = origin, .dir = angle, .radius = range, .a = a, .src = src, .push = o.push, .variant = o.variant } });
    return coneHit(g, src, origin, angle, range, half_angle, a, dmg, o.cc);
}

pub const TelegraphArgs = struct { kind: comp.FxKind = .telegraph_rect, range: f32 = 0, radius: f32 = 0, width: f32 = 0, inner: f32 = 0, dur: f32 = 0, extra_dur: f32 = 0, color: ?[3]f32 = null, at_cursor: bool = false, clamp_range: bool = false, origin_offset: f32 = 0, ability: ?*const data.Ability = null };

pub fn castEdge(h: *const comp.Hero, slot: u8, flag: *u8) bool {
    if (slot >= 4) return false;
    const bit: u8 = @as(u8, 1) << @intCast(slot);
    if (h.cast.slot == slot and h.cast.t > 0) {
        if ((flag.* & bit) == 0) {
            flag.* |= bit;
            return true;
        }
    } else {
        flag.* &= ~bit;
    }
    return false;
}

pub fn castTelegraph(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, flag: *u8, o: TelegraphArgs) void {
    if (!castEdge(h, slot, flag)) return;
    const a = o.ability orelse spellbook.resolveSlot(h, slot).def;
    const p = posOf(g, e);
    const to = h.cast.at.sub(p);
    const dir = dirTo(p, h.cast.at);
    var rng = if (o.range > 0) o.range else a.range;
    if (o.clamp_range) rng = @min(to.len(), rng);
    const rad = if (o.radius > 0) o.radius else a.radius;
    const dur = if (o.dur > 0) o.dur else h.cast.t + dt + o.extra_dur;
    const col = o.color orelse a.color;
    const team = teamOf(g, e);
    const origin = if (o.origin_offset != 0) p.add(dir.mul(o.origin_offset)) else p;
    const center = if (o.at_cursor) p.add(dir.mul(if (rng > 0) @min(to.len(), rng) else to.len())) else origin;
    switch (o.kind) {
        .telegraph_rect => g.fx(origin, .{ .kind = .telegraph_rect, .dur = dur, .radius = rng, .width = if (o.width > 0) o.width else rad, .dir = dir.angle(), .to = origin.add(dir.mul(rng)), .team = team, .color = col }),
        .telegraph_ring => g.fx(center, .{ .kind = .telegraph_ring, .dur = dur, .radius = rad, .inner = o.inner, .team = team, .color = col }),
        .telegraph_cone => g.fx(origin, .{ .kind = .telegraph_cone, .dur = dur, .radius = rng, .width = if (o.width > 0) o.width else rad, .dir = dir.angle(), .team = team, .color = col }),
        .telegraph_crescent => g.fx(center, .{ .kind = .telegraph_crescent, .dur = dur, .radius = rad, .width = if (o.width > 0) o.width else 160.0, .inner = o.inner, .dir = dir.angle(), .team = team, .color = col }),
        else => g.fx(center, .{ .kind = o.kind, .dur = dur, .radius = if (rng > 0) rng else rad, .width = o.width, .inner = o.inner, .dir = dir.angle(), .to = origin.add(dir.mul(rng)), .team = team, .color = col }),
    }
}

pub const LinearArgs = struct { start: ?Vec2 = null, dir: ?Vec2 = null, speed: ?f32 = null, range: ?f32 = null, width: ?f32 = null, dtype: ?data.DamageType = null, flags: comp.DamageFlags = .{ .ability = true }, pierce: ?bool = null, explode: ?f32 = null, push: ?f32 = null, color: ?[3]f32 = null, size: f32 = 40, blockable: bool = true, reflectable: bool = true, stop_on_wall: bool = false, arc_h: f32 = 0, no_collide: bool = false, vfx_variant: u8 = 0, curve: f32 = 0, vfx_slot: u8 = 255, hit_style: ?data.Style = null, victim_unit: Entity = .none, victim_team: u8 = 0, victim_hero: u8 = 255, has_victim_mesh: bool = false };

pub fn spawnLinear(g: *Game, src: Entity, cursor: Vec2, a: ?*const data.Ability, dmg: f32, o: LinearArgs) Entity {
    const p = posOf(g, src);
    const dir = o.dir orelse dirTo(p, cursor);
    const start = o.start orelse p.add(dir.mul(radiusOf(g, src)));
    return projectile.spawnLinear(g, .{ .src = src, .team = teamOf(g, src), .start = start, .dir = dir, .speed = o.speed orelse if (a) |ab| ab.speed else 0, .range = o.range orelse if (a) |ab| ab.range else 0, .width = o.width orelse if (a) |ab| ab.radius else 0, .dmg = dmg, .dtype = o.dtype orelse if (a) |ab| ab.dtype else .magic, .flags = o.flags, .pierce = o.pierce orelse if (a) |ab| ab.pierce else false, .explode = o.explode orelse if (a) |ab| ab.explode else 0, .push = o.push orelse if (a) |ab| ab.push else 0, .ability = a, .color = o.color orelse if (a) |ab| ab.color else style.moon, .size = o.size, .blockable = o.blockable, .reflectable = o.reflectable, .stop_on_wall = o.stop_on_wall, .arc_h = o.arc_h, .no_collide = o.no_collide, .vfx_variant = o.vfx_variant, .curve = o.curve, .vfx_slot = o.vfx_slot, .hit_style = o.hit_style, .victim_unit = o.victim_unit, .victim_team = o.victim_team, .victim_hero = o.victim_hero, .has_victim_mesh = o.has_victim_mesh });
}

pub const BoomerangArgs = struct { start: ?Vec2 = null, dir: ?Vec2 = null, speed: ?f32 = null, range: ?f32 = null, width: ?f32 = null, return_dmg: ?f32 = null, dtype: ?data.DamageType = null, return_dtype: ?data.DamageType = null, flags: comp.DamageFlags = .{ .ability = true }, pierce: bool = true, color: ?[3]f32 = null, size: f32 = 40, blockable: bool = true, reflectable: bool = true, vfx_variant: u8 = 0, vfx_slot: u8 = 255 };

pub fn spawnBoomerang(g: *Game, src: Entity, cursor: Vec2, a: ?*const data.Ability, dmg: f32, o: BoomerangArgs) Entity {
    const p = posOf(g, src);
    const dir = o.dir orelse dirTo(p, cursor);
    const start = o.start orelse p.add(dir.mul(radiusOf(g, src)));
    const dtype = o.dtype orelse if (a) |ab| ab.dtype else .physical;
    return projectile.spawnBoomerang(g, .{ .src = src, .team = teamOf(g, src), .start = start, .dir = dir, .speed = o.speed orelse if (a) |ab| ab.speed else 0, .range = o.range orelse if (a) |ab| ab.range else 0, .width = o.width orelse if (a) |ab| ab.radius else 0, .dmg = dmg, .return_dmg = o.return_dmg orelse dmg, .dtype = dtype, .return_dtype = o.return_dtype orelse dtype, .flags = o.flags, .pierce = o.pierce, .ability = a, .color = o.color orelse if (a) |ab| ab.color else style.moon, .size = o.size, .blockable = o.blockable, .reflectable = o.reflectable, .vfx_variant = o.vfx_variant, .vfx_slot = o.vfx_slot });
}

pub const HomingArgs = struct { start: ?Vec2 = null, speed: ?f32 = null, dtype: ?data.DamageType = null, flags: comp.DamageFlags = .{ .ability = true }, color: ?[3]f32 = null, size: f32 = 24, blockable: bool = true, reflectable: bool = true, vfx_variant: u8 = 0, no_collide: bool = false, arc_h: f32 = 0, curve: f32 = 0, vfx_slot: u8 = 255, hit_style: ?data.Style = null };

pub fn spawnHoming(g: *Game, src: Entity, target: Entity, a: ?*const data.Ability, dmg: f32, o: HomingArgs) Entity {
    return projectile.spawnHoming(g, .{ .src = src, .team = teamOf(g, src), .start = o.start orelse posOf(g, src), .target = target, .speed = o.speed orelse if (a) |ab| ab.speed else 0, .dmg = dmg, .dtype = o.dtype orelse if (a) |ab| ab.dtype else .magic, .flags = o.flags, .ability = a, .color = o.color orelse if (a) |ab| ab.color else style.moon, .size = o.size, .blockable = o.blockable, .reflectable = o.reflectable, .vfx_variant = o.vfx_variant, .no_collide = o.no_collide, .arc_h = o.arc_h, .curve = o.curve, .vfx_slot = o.vfx_slot, .hit_style = o.hit_style });
}

pub const OrbitArgs = struct { angle: f32 = 0, radius: f32 = 90, orbit_speed: f32 = 4.5, ttl: f32 = 2.5, fly_speed: f32 = 1100, dtype: ?data.DamageType = null, flags: comp.DamageFlags = .{ .ability = true }, color: ?[3]f32 = null, size: f32 = 24, blockable: bool = true, reflectable: bool = true, vfx_variant: u8 = 0, vfx_slot: u8 = 255 };

pub fn spawnOrbit(g: *Game, src: Entity, a: ?*const data.Ability, dmg: f32, o: OrbitArgs) Entity {
    return projectile.spawnOrbit(g, .{ .src = src, .team = teamOf(g, src), .angle = o.angle, .radius = o.radius, .orbit_speed = o.orbit_speed, .ttl = o.ttl, .fly_speed = o.fly_speed, .dmg = dmg, .dtype = o.dtype orelse if (a) |ab| ab.dtype else .magic, .flags = o.flags, .ability = a, .color = o.color orelse if (a) |ab| ab.color else style.moon, .size = o.size, .blockable = o.blockable, .reflectable = o.reflectable, .vfx_variant = o.vfx_variant, .vfx_slot = o.vfx_slot });
}

pub const ZoneArgs = struct { tick_interval: f32 = 0, dmg: f32 = 0, dtype: data.DamageType = .magic, slot: u8 = 255, tag: u8 = 0, no_vfx: bool = false, follow_owner: bool = false, arm_t: f32 = 0, charge_dur: f32 = 0, cc: data.Cc = .none, cc_dur: f32 = 0, cc_amt: f32 = 0 };

pub fn spawnZone(g: *Game, src: Entity, p: Vec2, radius: f32, dur: f32, o: ZoneArgs) ?*field.Field {
    const idx = g.fields.spawnGroundZone(src, teamOf(g, src), p, radius, dur, o.tick_interval, o.dmg, o.dtype) orelse return null;
    const f = &g.fields.list[idx];
    f.slot = o.slot;
    f.tag = o.tag;
    f.no_vfx = o.no_vfx;
    f.follow_owner = o.follow_owner;
    f.arm_t = o.arm_t;
    f.charge_dur = o.charge_dur;
    f.cc = o.cc;
    f.cc_dur = o.cc_dur;
    f.cc_amt = o.cc_amt;
    return f;
}

pub const TrapArgs = struct { arm_t: f32 = 1.0, dur: f32 = 60.0, dmg: f32 = 0, dtype: data.DamageType = .magic, cc: data.Cc = .none, cc_dur: f32 = 0, cc_amt: f32 = 0, tag: u8 = 0, slot: u8 = 255, charge_dur: f32 = 0, fuse_dur: f32 = 0, no_vfx: bool = false };

pub fn spawnTrap(g: *Game, src: Entity, p: Vec2, radius: f32, o: TrapArgs) ?*field.Field {
    const idx = g.fields.spawnTrap(src, teamOf(g, src), p, radius, o.arm_t, o.dur, o.dmg, o.dtype, o.cc, o.cc_dur, o.cc_amt, o.tag) orelse return null;
    const f = &g.fields.list[idx];
    f.slot = o.slot;
    f.charge_dur = o.charge_dur;
    f.fuse_dur = o.fuse_dur;
    f.no_vfx = o.no_vfx;
    return f;
}

pub fn fireBolt(g: *Game, src: Entity, cursor: Vec2, a: *const data.Ability, dmg: f32, speed: f32, range: f32, width: f32, pierce: bool) Entity {
    return spawnLinear(g, src, cursor, a, dmg, .{ .speed = speed, .range = range, .width = width, .pierce = pierce });
}

pub fn dashHit(g: *Game, e: Entity, cursor: Vec2, range: f32, speed: f32, radius: f32, a: *const data.Ability, dmg: f32, cc: CcHit, wall_mode: effect.WallMode) u8 {
    const start = posOf(g, e);
    if (!effect.dashUnit(g, e, .{ .cursor = cursor, .range = range, .speed = speed, .wall_mode = wall_mode })) return 0;
    if (radius <= 0) return 0;
    const m = mov(g, e) orelse return 0;
    const end = start.add(m.dash_vel.mul(m.dash_t));
    const delta = end.sub(start);
    return rectHit(g, e, start, delta.angle(), delta.len(), radius, a, dmg, cc);
}

pub fn startChannel(h: *comp.Hero, slot: u8, dur: f32, cursor: Vec2, target: Entity, can_move: bool) void {
    h.kit.dyn.channel = .{ .active = dur > 0, .slot = slot, .t = dur, .dur = dur, .cursor = cursor, .target = target, .can_move = can_move };
}

pub fn pointBlankRange(a: *const data.Ability) f32 {
    return if (a.range > 0) a.range else if (a.radius > 0) a.radius else 300;
}

pub fn hpFrac(h: *const comp.Health) f32 {
    return if (h.max > 0) h.hp / h.max else 0;
}

pub fn myHpFrac(ctx: kit_api.AiCtx) f32 {
    return if (hp(ctx.g, ctx.e)) |h| hpFrac(h) else 1;
}

pub fn aiCast(ctx: kit_api.AiCtx, max_dist: f32, at: Vec2) bool {
    if (ctx.dist <= max_dist) return ctx.cast(at);
    return false;
}

pub fn aiLead(ctx: kit_api.AiCtx, max_dist: f32, lead: f32) bool {
    return aiCast(ctx, max_dist, ctx.tp.add(ctx.vel.mul(lead)));
}

pub fn aiTarget(ctx: kit_api.AiCtx, max_dist: f32) bool {
    return aiCast(ctx, max_dist, ctx.tp);
}

pub fn aiSelf(ctx: kit_api.AiCtx, max_dist: f32) bool {
    return aiCast(ctx, max_dist, ctx.p);
}

pub fn aiBand(ctx: kit_api.AiCtx, min_dist: f32, max_dist: f32, at: Vec2) bool {
    if (ctx.dist > min_dist and ctx.dist <= max_dist) return ctx.cast(at);
    return false;
}

pub fn aiLowHp(ctx: kit_api.AiCtx, max_dist: f32, frac: f32) bool {
    return if (ctx.dist <= max_dist and myHpFrac(ctx) < frac) ctx.cast(ctx.p) else false;
}

pub fn aiExec(ctx: kit_api.AiCtx, max_dist: f32, frac: f32) bool {
    return if (ctx.dist <= max_dist and hpFrac(ctx.ehp) < frac) ctx.cast(ctx.tp) else false;
}

pub fn standardAiCombo(ctx: kit_api.AiCtx) bool {
    const s = ctx.st;
    const a = ctx.a;
    const tp = ctx.tp;
    const vel = ctx.vel;
    const dist = ctx.dist;
    const my_hp = hp(ctx.g, ctx.e) orelse return false;
    switch (a.kind) {
        .self_buff => if (dist < @max(s.range + 150, 500) and (a.shield > 0 or my_hp.hp < my_hp.max * 0.8 or ctx.slot == 3)) return ctx.cast(ctx.p),
        .nova => if (dist <= a.radius * 0.9) return ctx.cast(ctx.p),
        .cone => if (dist <= a.range * 0.9) return ctx.cast(tp.add(vel.mul(0.15))),
        .dash => if (dist > s.range * 0.8 and dist <= a.range + 150) return ctx.cast(tp),
        .bolt, .zone => if (dist <= a.range * 0.92) return ctx.cast(tp.add(vel.mul(0.25))),
        .special => {
            const r = if (a.range > 0) a.range else if (a.radius > 0) a.radius else s.range + 150;
            const ok = if (ctx.slot == 3)
                dist <= r * 0.9 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85)
            else
                dist <= r * 0.92;
            if (ok) {
                return ctx.cast(tp.add(vel.mul(0.2)));
            }
        },
    }
    return false;
}

pub fn runSim(g: *Game, sec: f32) void {
    const end = g.time + sec;
    while (g.time < end and g.winner == null) g.tick();
}

pub fn testDuel(kind: data.HeroKind) !*Game {
    const g = try Game.create(std.testing.allocator, .{ .player = kind, .sandbox = true });
    while (g.w.get(g.player, .hero).?.level < 18) g.giveXp(g.player, 1000);
    for (0..5) |_| for (0..4) |i| g.command(g.player, .{ .level = @intCast(3 - i) });
    g.teleport(g.player, .{ .x = 6400, .y = 7000 });
    var tq = g.w.query(&.{ .tower, .stats });
    while (tq.next()) |r| r.get(.stats).range = 0;
    for (g.heroes) |t| for (t) |e| if (!e.eql(g.player)) {
        if (g.w.get(e, .bot)) |b| b.think = 1e9;
    };
    g.tick();
    return g;
}

pub const Rig = struct {
    g: *Game,
    me: Entity,
    foe: Entity,
    ally: Entity,

    pub fn init(kind: data.HeroKind) !Rig {
        const g = try testDuel(kind);
        return .{ .g = g, .me = g.player, .foe = g.heroes[1][0], .ally = g.heroes[0][1] };
    }

    pub fn deinit(r: *Rig) void {
        r.g.destroy();
    }

    pub fn foeAt(r: *Rig, x: f32, y: f32) void {
        r.g.teleport(r.foe, .{ .x = x, .y = y });
        r.g.tick();
    }

    pub fn meAt(r: *Rig, x: f32, y: f32) void {
        r.g.teleport(r.me, .{ .x = x, .y = y });
        r.g.tick();
    }

    pub fn maxLevel(r: *Rig, e: Entity) void {
        const eh = hero(r.g, e) orelse return;
        while (eh.level < 18) r.g.giveXp(e, 1000);
        r.g.tick();
    }

    pub fn maxFoe(r: *Rig) void {
        r.maxLevel(r.foe);
    }

    pub fn fullMp(r: *Rig) void {
        if (hero(r.g, r.me)) |mh| if (st(r.g, r.me)) |ms| {
            mh.mp = ms.mp;
        };
    }

    pub fn foePos(r: *const Rig) Vec2 {
        return posOf(r.g, r.foe);
    }

    pub fn myPos(r: *const Rig) Vec2 {
        return posOf(r.g, r.me);
    }

    pub fn cast(r: *Rig, slot: u8, at: Vec2) void {
        r.g.command(r.me, .{ .cast = .{ .slot = slot, .at = at } });
    }

    pub fn castAt(r: *Rig, e: Entity, slot: u8, at: Vec2) void {
        r.g.command(e, .{ .cast = .{ .slot = slot, .at = at } });
    }

    pub fn attack(r: *Rig, target: Entity) void {
        r.g.command(r.me, .{ .attack = target });
    }

    pub fn stop(r: *Rig) void {
        r.g.command(r.me, .stop);
    }

    pub fn run(r: *Rig, sec: f32) void {
        runSim(r.g, sec);
    }

    pub fn tick(r: *Rig) void {
        r.g.tick();
    }

    pub fn tickN(r: *Rig, n: usize) void {
        for (0..n) |_| r.g.tick();
    }

    pub fn foeHp(r: *const Rig, f: Entity) f32 {
        return if (hp(r.g, f)) |h| h.hp else 0;
    }

    pub fn myHp(r: *const Rig) f32 {
        return r.foeHp(r.me);
    }

    pub fn hasBuff(r: *const Rig, e: Entity, k: comp.BuffKind) bool {
        return if (buf(r.g, e)) |b| b.has(k) else false;
    }

    pub fn hasFx(r: *const Rig, kind: comp.FxKind) bool {
        var q = r.g.w.query(&.{.fx});
        while (q.next()) |fr| if (fr.get(.fx).kind == kind) return true;
        return false;
    }
};

comptime {
    std.testing.refAllDecls(@This());
    std.testing.refAllDecls(Rig);
    std.testing.refAllDecls(CcHit);
    if (@import("builtin").is_test) _ = &testCommon;
}

fn testCommon() !void {
    var r = try Rig.init(.ahri);
    defer r.deinit();

    r.foeAt(6750, 7000);
    r.maxFoe();
    r.fullMp();
    try std.testing.expect(unit(r.g, r.me) != null);
    try std.testing.expect(hp(r.g, r.me) != null);
    try std.testing.expect(st(r.g, r.me) != null);
    try std.testing.expect(buf(r.g, r.me) != null);
    try std.testing.expect(mov(r.g, r.me) != null);
    try std.testing.expect(pos(r.g, r.me) != null);
    try std.testing.expect(hero(r.g, r.me) != null);
    try std.testing.expect(atk(r.g, r.me) != null);
    try std.testing.expect(ord(r.g, r.me) != null);
    try std.testing.expect(radiusOf(r.g, r.me) > 0);
    try std.testing.expect(statsOf(r.g, r.me).hp > 0);

    var t: f32 = dt * 1.5;
    tickDown(&t, dt);
    try std.testing.expect(t > 0);
    tickDown(&t, dt);
    try std.testing.expectEqual(@as(f32, 0), t);

    var w: f32 = dt * 1.5;
    try std.testing.expect(!tickWindow(&w));
    try std.testing.expect(tickWindow(&w));
    try std.testing.expectEqual(@as(f32, 0), w);
    try std.testing.expect(!tickWindow(&w));

    try std.testing.expectEqual(@as(f32, 55), manaLinear(0, 55, 10));
    try std.testing.expectEqual(@as(f32, 75), manaLinear(3, 55, 10));
    const tbl = [_]f32{ 40, 30, 20 };
    try std.testing.expectEqual(@as(f32, 40), manaTable(0, &tbl));
    try std.testing.expectEqual(@as(f32, 30), manaTable(2, &tbl));
    try std.testing.expectEqual(@as(f32, 20), manaTable(9, &tbl));

    const mh = hero(r.g, r.me).?;
    try std.testing.expect(slotMana(mh, 0) > 0);
    try std.testing.expect(abilityOf(mh, 0).range > 0);
    mh.kit.dyn.recast.arm(12.0, dt * 1.5, 2);
    try std.testing.expect(!recastStep(mh, 2));
    try std.testing.expect(recastStep(mh, 2));
    try std.testing.expectEqual(@as(f32, 12.0), mh.cd[2]);

    mh.kit.dyn.recast.arm(12.0, dt * 1.5, 2);
    mh.cd[2] = 0;
    try std.testing.expect(!recastStep(mh, 255));
    try std.testing.expect(recastStep(mh, 255));
    try std.testing.expectEqual(@as(f32, 0), mh.cd[2]);

    addBuff(r.g, r.me, .{ .kind = .unstoppable, .time = 1.0 });
    try std.testing.expect(r.hasBuff(r.me, .unstoppable));
    addMs(r.g, r.me, 0.25, 1.0, true);
    addMs(r.g, r.foe, 0.20, 1.0, false);
    try std.testing.expect(r.hasBuff(r.me, .ms));
    try std.testing.expect(r.hasBuff(r.foe, .ms));

    const my_hp0 = r.myHp();
    hp(r.g, r.me).?.hp = my_hp0 * 0.5;
    try std.testing.expect(healUnit(r.g, r.me, r.me, 100.0) > 0);
    shieldUnit(r.g, r.me, 150.0, 2.0);
    try std.testing.expect(hp(r.g, r.me).?.shield > 0);

    const foe_hp0 = r.foeHp(r.foe);
    r.cast(0, r.foePos());
    r.run(0.5);
    try std.testing.expect(r.foeHp(r.foe) < foe_hp0);

    const ab = abilityOf(mh, 0);
    _ = spawnLinear(r.g, r.me, r.foePos(), ab, 10, .{});
    _ = spawnBoomerang(r.g, r.me, r.foePos(), ab, 10, .{});
    _ = spawnHoming(r.g, r.me, r.foe, ab, 10, .{});
    _ = spawnOrbit(r.g, r.me, ab, 10, .{});
    try std.testing.expect(spawnZone(r.g, r.me, r.foePos(), 100, 1.0, .{ .slot = 2, .tag = 7 }) != null);
    try std.testing.expect(spawnTrap(r.g, r.me, r.foePos(), 80, .{ .slot = 1, .tag = 8 }) != null);
    _ = burstHit(r.g, r.me, r.foePos(), 150, ab, 20, .{ .cc = .of(ab) });
    _ = coneBurst(r.g, r.me, r.myPos(), 0, 300, 0.6, ab, 10, .{});
    _ = applyCc(r.g, r.me, r.foe, .slow, 0.5, 0.2);
    displaceUnit(r.g, r.foe, r.myPos(), 50);
    _ = dashUnit(r.g, r.me, .{ .cursor = r.foePos(), .range = 200, .speed = 1200 });

    r.castAt(r.me, 1, r.myPos());
    r.tickN(2);
    try std.testing.expect(r.myHp() > 0);

    var flag: u8 = 0;
    mh.cast = .{ .slot = 0, .t = 0.25, .at = r.foePos() };
    castTelegraph(r.g, r.me, mh, 0, &flag, .{ .kind = .telegraph_rect });
    castTelegraph(r.g, r.me, mh, 0, &flag, .{ .kind = .telegraph_rect });
    mh.cast = .{ .slot = 2, .t = 0.25, .at = r.foePos() };
    castTelegraph(r.g, r.me, mh, 2, &flag, .{ .kind = .telegraph_ring, .at_cursor = true, .radius = 120 });
    mh.cast = .{};
    try std.testing.expect(r.hasFx(.telegraph_rect));
    try std.testing.expect(r.hasFx(.telegraph_ring));

    const ms_stats = st(r.g, r.me).?;
    const a_ctx: kit_api.AiCtx = .{ .g = r.g, .e = r.me, .h = mh, .st = ms_stats, .p = r.myPos(), .slot = 1, .a = ab, .tp = r.foePos(), .vel = .{}, .dist = 300, .ehp = hp(r.g, r.foe).? };
    try std.testing.expect(!aiCast(a_ctx, 200, r.foePos()));
    try std.testing.expect(aiLead(a_ctx, 400, 0.2));
    try std.testing.expect(aiTarget(a_ctx, 400));
    try std.testing.expect(aiSelf(a_ctx, 400));
    try std.testing.expect(aiBand(a_ctx, 200, 400, r.foePos()));
    try std.testing.expect(!aiBand(a_ctx, 350, 500, r.foePos()));
    hp(r.g, r.me).?.hp = 10;
    try std.testing.expect(aiLowHp(a_ctx, 400, 0.5));
    hp(r.g, r.foe).?.hp = 10;
    try std.testing.expect(aiExec(a_ctx, 400, 0.5));
}

test "common helpers and rig" {
    try testCommon();
}
