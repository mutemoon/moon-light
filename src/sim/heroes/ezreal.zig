const c = @import("common.zig");

const w = .{ .speed = 1700.0, .width = 60.0, .range = 1200.0 };

pub const def: c.data.HeroDef = .{
    .name = "伊泽瑞尔",
    .title = "探险家",
    .role = "射手",
    .lore = "精通奥术艺术的潇洒冒险家，在各大战场上纵横交错地编织着神秘飞弹。",
    .passive = .{ "咒能激射", "技能命中可获得持续6秒的叠加攻速加成（最多5层）。" },
    .base = .{ .hp = 600, .mp = 375, .hp_regen = 4.0, .mp_regen = 8.5, .ad = 62, .armor = 24, .mr = 30, .attack_speed = 0.625, .ms = 325, .range = 550 },
    .per = .{ .hp = 102, .mp = 70, .hp_regen = 0.65, .mp_regen = 0.65, .ad = 2.75, .armor = 4.7, .mr = 1.3, .as_pct = 0.025 },
    .projectile_speed = 2000,
    .visual_base = .fiora,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .ionian_boots, .trinity_force, .spear_shojin, .eclipse, .bloodthirster },
    .abilities = .{
        .{ .name = "Q", .desc = "发射一束飞弹造成物理伤害，附带攻击特效并减少所有技能1.5秒冷却时间。", .kind = .special, .style = .bolt_phys, .cd = 5.5, .cd_per = 0.25, .mana = 28, .dmg = 20, .dmg_per = 25, .ad = 1.30, .ap = 0.15, .dtype = .physical, .range = 1200, .radius = 60, .speed = 2000, .windup = 0.25, .recover = 0.05 },
        .{ .name = "W", .desc = "发射一个法球，附着在首个敌方英雄、野怪或建筑上4秒。下次命中会引爆该法球造成魔法伤害并返还法力值。", .kind = .special, .style = .bolt_magic, .cd = 8.0, .mana = 50, .dmg = 80, .dmg_per = 55, .ad = 1.00, .ap = 0.70, .dtype = .magic, .range = 1200, .radius = 60, .speed = 1700, .windup = 0.25, .recover = 0.05 },
        .{ .name = "E", .desc = "闪现至目标位置，并向最近敌人发射一枚追踪魔法飞弹，优先攻击秘术标记的目标。", .kind = .special, .style = .dash_strike, .cd = 26.0, .cd_per = 3.0, .mana = 70, .dmg = 80, .dmg_per = 50, .ad = 0.60, .ap = 0.75, .dtype = .magic, .range = 475, .radius = 750, .speed = 2000, .windup = 0.25, .recover = 0.05 },
        .{ .name = "R", .desc = "发射一道全图穿透的能量波，沿途对敌人造成重度魔法伤害。", .kind = .special, .style = .ult_burst, .cd = 120.0, .cd_per = 15.0, .mana = 100, .dmg = 350, .dmg_per = 200, .ad = 1.00, .ap = 0.90, .dtype = .magic, .range = 22000, .radius = 160, .speed = 2000, .pierce = true, .windup = 1.0, .recover = 0.10 },
    },
};

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const n = h.kit.dyn.stacks.count;
    if (n > 0) s.as_pct += 0.10 * @as(f32, @floatFromInt(n));
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (slot == 2) if (c.buf(g, e)) |b| if (c.effect.blocksDash(b)) return false;
    return true;
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    h.kit.dyn.u[1] = slot;
}
fn bonusAd(h: *const c.comp.Hero, ad: f32) f32 {
    return @max(0.0, ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn clearProj(g: *c.Game, ent: *c.Entity) void {
    if (ent.isNone()) return;
    if (g.w.get(ent.*, .proj) != null) g.w.kill(ent.*);
    ent.* = .none;
}
fn stopW(g: *c.Game, d: *c.kits.DynState) void {
    clearProj(g, &d.ent[1]);
    d.f[1] = 0;
}
fn clearVisualQ(g: *c.Game, h: *c.comp.Hero, dst_pos: c.Vec2) void {
    const d = c.dyn(h);
    var best_idx: ?usize = null;
    var best_d: f32 = c.std.math.floatMax(f32);
    for (2..4) |idx| {
        if (d.ent[idx].isNone()) continue;
        if (g.w.get(d.ent[idx], .proj) == null) {
            d.ent[idx] = .none;
            continue;
        }
        const dist = c.posOf(g, d.ent[idx]).dist(dst_pos);
        if (dist < best_d) {
            best_d = dist;
            best_idx = idx;
        }
    }
    if (best_idx) |idx| {
        g.w.kill(d.ent[idx]);
        d.ent[idx] = .none;
    }
}
fn emitArea(g: *c.Game, src: c.Entity, a: *const c.data.Ability, p: c.Vec2, dir: f32, radius: f32, variant: u8) void {
    g.emit(.{ .area = .{ .p = p, .dir = dir, .radius = radius, .a = a, .src = src, .variant = variant } });
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const pos = c.posOf(ctx.g, ctx.e);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const dir = c.dirTo(pos, ctx.cursor);
    const rank = @max(@as(u8, 1), ctx.spell.rank);
    const r_f: f32 = @floatFromInt(rank - 1);
    const bad = bonusAd(ctx.h, ctx.stats.ad);
    const start = pos.add(dir.mul(u.radius));
    if (ctx.spell.origin_slot == 0) {
        _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, null, ctx.dmg, .{ .start = start, .dir = dir, .speed = ctx.spell.def.speed, .range = ctx.spell.def.range, .width = ctx.spell.def.radius, .dtype = .physical, .flags = .{ .basic = true, .ability = true }, .pierce = false, .color = ctx.spell.def.color, .size = 34 });
        const vis_q = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = start, .dir = dir, .dtype = .physical, .flags = .{}, .pierce = true, .no_collide = true, .size = 34 });
        const q_idx: usize = if (ctx.h.kit.dyn.ent[2].isNone() or ctx.g.w.get(ctx.h.kit.dyn.ent[2], .proj) == null) 2 else 3;
        if (q_idx == 3) clearProj(ctx.g, &ctx.h.kit.dyn.ent[3]);
        ctx.h.kit.dyn.ent[q_idx] = vis_q;
    } else if (ctx.spell.origin_slot == 1) {
        clearProj(ctx.g, &ctx.h.kit.dyn.ent[1]);
        ctx.h.kit.dyn.pt[0] = start;
        ctx.h.kit.dyn.pt[1] = dir;
        ctx.h.kit.dyn.f[1] = w.range;
        ctx.h.kit.dyn.u[0] = rank;
        ctx.h.kit.dyn.ent[1] = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, .{ .start = start, .dir = dir, .speed = w.speed, .range = w.range, .width = w.width, .dtype = .magic, .flags = .{}, .pierce = true, .no_collide = true, .size = 38 });
    } else if (ctx.spell.origin_slot == 2) {
        const dest = ctx.g.nav.snap(pos.add(dir.mul(@min(ctx.spell.def.range, ctx.cursor.sub(pos).len()))));
        _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = dest, .range = ctx.spell.def.range, .speed = 25000.0, .slot = 255, .wall_mode = .free });
        const origin = if (dest.dist(pos) >= 1.0) dest else pos;
        emitArea(ctx.g, ctx.e, ctx.spell.def, origin, if (dest.dist(pos) >= 1.0) dest.sub(pos).angle() else dir.angle(), 120, 0);
        const m = ctx.h.kit.dyn.ent[0];
        const keep = !m.isNone() and ctx.h.kit.dyn.f[0] > 0 and ctx.g.targetable(m, u.team) and !c.kits.realmIsolated(ctx.g, ctx.e, m) and if (c.unit(ctx.g, m)) |mu| !mu.kind.structure() and c.posOf(ctx.g, m).dist(origin) - mu.radius <= 750.0 else false;
        const tgt = if (keep) m else c.nearestEnemy(ctx.g, ctx.e, origin, 750.0);
        if (!tgt.isNone()) _ = c.spawnHoming(ctx.g, ctx.e, tgt, ctx.spell.def, 80.0 + 50.0 * r_f + bad * 0.60 + ctx.stats.ap * 0.75, .{ .start = origin, .speed = 2000.0, .dtype = .magic, .size = 24 });
    } else if (ctx.spell.origin_slot == 3) {
        emitArea(ctx.g, ctx.e, ctx.spell.def, start, dir.angle(), 160.0, 0);
        _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 350.0 + 200.0 * r_f + bad * 1.00 + ctx.stats.ap * 0.90, .{ .start = start, .dir = dir, .speed = 2000.0, .range = 22000.0, .width = 160.0, .dtype = .magic, .pierce = true, .size = 70 });
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);
    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0 or g.aliveUnit(d.ent[0]) == null) {
            d.f[0] = 0;
            d.ent[0] = .none;
        }
    }
    if (d.f[1] <= 0) return;
    const u = c.unit(g, e) orelse return;
    const from = d.pt[0];
    const step = @min(w.speed * c.dt, d.f[1]);
    const to = from.add(d.pt[1].mul(step));
    if (g.fields.checkProjectile(u.team, from, to, w.width)) |hit| if (hit.kind == .block_proj or hit.kind == .intercept_first_proj) return stopW(g, d);
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (!g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
        if (!(tu.kind == .hero or tu.kind.wild() or tu.kind.structure())) continue;
        const up = r.get(.pos).p;
        if (c.Vec2.segDist(up, from, to) > w.width + tu.radius) continue;
        const proj_d = up.sub(from).dot(d.pt[1]);
        if (proj_d < best_d) {
            best_d = proj_d;
            best = r.e;
        }
    }
    if (!best.isNone()) {
        stopW(g, d);
        d.ent[0] = best;
        d.f[0] = 4.0;
        _ = d.stacks.add(5, 6.0);
        emitArea(g, e, &def.abilities[1], c.posOf(g, best), d.pt[1].angle(), 95, 1);
        return;
    }
    d.pt[0] = to;
    d.f[1] -= step;
    if (d.f[1] <= 0) stopW(g, d);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc) return;
    const d = c.dyn(h);
    if (flags.basic and flags.ability) {
        for (&h.cd) |*cd| c.tickDown(cd, 1.5);
        _ = d.stacks.add(5, 6.0);
        const dst_pos = c.posOf(g, dst);
        clearVisualQ(g, h, dst_pos);
        emitArea(g, src, &def.abilities[0], dst_pos, c.dirTo(c.posOf(g, src), dst_pos).angle(), 85, 0);
    } else if (flags.ability) _ = d.stacks.add(5, 6.0);
    if (d.ent[0].isNone() or d.f[0] <= 0 or !dst.eql(d.ent[0])) return;
    d.ent[0] = .none;
    d.f[0] = 0;
    const st = c.st(g, src).?.*;
    const ri: f32 = @floatFromInt(c.rankIdx(d.u[0], 5));
    const w_dmg = 80.0 + 55.0 * ri + bonusAd(h, st.ad) * 1.00 + st.ap * (0.70 + 0.05 * ri);
    emitArea(g, src, &def.abilities[1], c.posOf(g, dst), 0, 135, 2);
    g.hit(.{ .src = src, .dst = dst, .amount = w_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
    _ = d.stacks.add(5, 6.0);
    if (flags.ability) h.mp = @min(st.mp, h.mp + 60.0 + c.slotMana(h, if (flags.basic) 0 else d.u[1]));
}
fn hasArea(g: *c.Game, name: []const u8, variant: ?u8) bool {
    for (g.events.items) |ev| if (ev == .area and c.std.mem.eql(u8, ev.area.a.name, name) and (variant == null or ev.area.variant == variant.?)) return true;
    return false;
}
fn resetCast(r: *c.Rig, h: *c.comp.Hero, slot: usize) void {
    h.cd[slot] = 0;
    h.cast_lock = 0;
    r.g.events.clearRetainingCapacity();
}

test "ezreal Q cooldown reduction, W mark pop, E blink+bolt, R wave, passive AS" {
    if (comptime !@hasField(c.data.HeroKind, "ezreal")) return;
    var r = try c.Rig.init(.ezreal);
    defer r.deinit();
    r.maxFoe();
    const spot = r.myPos();
    const foe_pos = spot.add(.{ .x = 400, .y = 0 });
    r.foeAt(foe_pos.x, foe_pos.y);
    const h = c.hero(r.g, r.me).?;
    h.cd[2] = 10.0;
    const hp0 = r.foeHp(r.foe);
    const stacks0 = h.kit.dyn.stacks.count;
    r.g.events.clearRetainingCapacity();
    r.cast(1, foe_pos);
    r.run(0.5);
    try c.std.testing.expect(h.kit.dyn.ent[0].eql(r.foe) and h.kit.dyn.ent[1].isNone() and hasArea(r.g, "W", 1));
    r.g.events.clearRetainingCapacity();
    const mp_before_q = h.mp;
    r.cast(0, foe_pos);
    r.run(0.6);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0 and h.cd[2] < 8.5 and h.kit.dyn.ent[0].isNone() and h.kit.dyn.ent[2].isNone() and h.mp > mp_before_q and h.kit.dyn.stacks.count > stacks0 and hasArea(r.g, "Q", null) and hasArea(r.g, "W", 2));
    resetCast(&r, h, 2);
    const hp_before_e = r.foeHp(r.foe);
    r.cast(2, spot.add(.{ .x = 200, .y = 0 }));
    r.run(0.6);
    try c.std.testing.expect(r.myPos().x > spot.x + 100.0 and r.foeHp(r.foe) < hp_before_e and hasArea(r.g, "E", null));
    resetCast(&r, h, 3);
    const hp_before_r = r.foeHp(r.foe);
    r.cast(3, foe_pos);
    r.run(0.5);
    try c.std.testing.expect(r.foeHp(r.foe) >= hp_before_r and !hasArea(r.g, "R", null));
    r.run(1.0);
    try c.std.testing.expect(r.foeHp(r.foe) < hp_before_r and hasArea(r.g, "R", null));
}
