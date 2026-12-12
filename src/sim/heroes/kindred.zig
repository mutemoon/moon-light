const c = @import("common.zig");

const K = .{ .q_r = @as(f32, 300.0), .w_r = @as(f32, 500.0), .e_r = @as(f32, 500.0), .r_r = @as(f32, 535.0), .w_tag = @as(u8, 1), .e_tag = @as(u8, 2) };

pub const def: c.data.HeroDef = .{
    .name = "千珏",
    .title = "永猎双子",
    .role = "远程 · 射手打野",
    .lore = "羊灵挽弓，狼灵噬魂；凡被双子印记锁定之人，终将在林间迎来终末。",
    .passive = .{ "千珏之印", "标记敌方英雄或大型野怪，击杀或助攻叠层，提升攻击距离与技能伤害" },
    .base = .{ .hp = 610, .mp = 300, .hp_regen = 1.4, .mp_regen = 1.4, .ad = 65, .armor = 29, .mr = 30, .attack_speed = 0.644, .ms = 325, .range = 500 },
    .per = .{ .hp = 104, .mp = 35, .hp_regen = 0.11, .mp_regen = 0.08, .ad = 3.25, .armor = 4.7, .mr = 1.3, .as_pct = 0.0385 },
    .projectile_speed = 2000,
    .visual_base = .ash,
    .abilities = .{
        .{ .name = "舞动之箭", .desc = "向目标方向翻滚至多 300 码，射出至多 3 支箭矢伤害敌人并获得随印记层数成长的攻速加成", .kind = .special, .style = .dash_strike, .cd = 9, .mana = 35, .dmg = 40, .dmg_per = 25, .dtype = .physical, .range = K.q_r, .radius = 500, .windup = 0, .recover = 0.06 },
        .{ .name = "狼灵狂热", .desc = "狼灵标记 500 码领域，持续 8.5 秒自动撕咬区域内敌人造成魔法伤害", .kind = .special, .style = .zone_magic, .cd = 18, .cd_per = 1, .mana = 40, .dmg = 25, .dmg_per = 5, .ap = 0.20, .dtype = .magic, .range = K.w_r, .radius = K.w_r, .windup = 0.10, .recover = 0.06 },
        .{ .name = "横生惧意", .desc = "射箭减速目标 30% 并标记；第 3 次普攻触发狼灵扑击造成物理伤害与已损生命额外伤害", .kind = .special, .style = .bolt_phys, .cd = 14, .cd_per = 1.5, .mana = 50, .dmg = 80, .dmg_per = 30, .dtype = .physical, .range = K.e_r, .radius = 500, .windup = 0.14, .recover = 0.08 },
        .{ .name = "羊灵生息", .desc = "在脚下展开持续 4 秒的庇护领域，领域内单位生命不会低于 10% 最大生命，结束时为范围内单位治疗", .kind = .special, .style = .ult_control, .cd = 160, .cd_per = 20, .mana = 100, .range = K.r_r, .radius = K.r_r, .windup = 0.15, .recover = 0.08 },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .boots, .berserkers, .trinity_force, .infinity_edge, .botrk, .bloodthirster, .deaths_dance },
};

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
}
fn pickHeroMark(g: *c.Game, team: u8, ref: c.Vec2, max_d: f32) c.Entity {
    var best: c.Entity = .none;
    var bd = max_d;
    for (g.heroes[1 - team]) |fe| {
        if (g.aliveUnit(fe) == null or g.hollow(fe)) continue;
        const d = c.posOf(g, fe).dist(ref);
        if (d < bd) {
            bd = d;
            best = fe;
        }
    }
    return best;
}
fn clampRespite(g: *c.Game, src: c.Entity, dst: c.Entity, hp: *c.comp.Health, max_hp: f32, dur: f32) void {
    const floor = max_hp * 0.10;
    if (hp.hp < floor) hp.hp = floor;
    if (dur > 0 and hp.hp <= floor + 1.0) setMarker(g, src, dst, 41.5, 42.5, 42.0, dur);
}
fn isLargeWild(kind: c.data.UnitKind) bool {
    return switch (kind) {
        .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big, .dragon, .baron => true,
        else => false,
    };
}
fn setMarker(g: *c.Game, src: c.Entity, dst: c.Entity, min_v: f32, max_v: f32, val: ?f32, dur: f32) void {
    if (dst.isNone()) return;
    const bf = c.buf(g, dst) orelse return;
    var changed = false;
    for (&bf.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.value >= min_v and x.value <= max_v) {
        if (val) |v| {
            x.value = v;
            x.time = dur;
            x.dur = dur;
            return;
        }
        x.* = .{};
        changed = true;
    };
    if (val) |v| bf.add(.{ .kind = .stats, .value = v, .time = dur, .dur = dur, .src = src }) else if (changed) bf.settle();
}
fn spawnWolf(g: *c.Game, e: c.Entity, team: u8, pos: c.Vec2, dest: c.Vec2, ms: f32, range: f32, ttl: f32, tag: u8, dash_spd: f32) void {
    c.summon.killOldest(g, e, tag, 0);
    const we = c.summon.spawn(g, .{ .owner = e, .team = team, .kind = .pet, .p = pos, .hp = 9999, .ad = 0, .ms = ms, .range = range, .attack_speed = 0.5, .radius = 40, .ttl = ttl, .leash = 2400, .untargetable = true, .tag = tag });
    _ = c.dashUnit(g, we, .{ .cursor = dest, .range = pos.dist(dest) + 10.0, .speed = dash_spd, .wall_mode = .free });
}
fn findETarget(g: *c.Game, src: c.Entity, h: *const c.comp.Hero, cursor: ?c.Vec2) c.Entity {
    const pos = c.posOf(g, src);
    const max_r = K.e_r + extraRange(h);
    const team = c.teamOf(g, src);
    const cur = cursor orelse return c.nearestEnemy(g, src, pos, max_r);
    var best: c.Entity = .none;
    var bd: f32 = c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const ep = r.get(.pos).p;
        if (ep.dist(pos) - u.radius > max_r) continue;
        const d = ep.dist(cur) - if (u.kind == .hero) @as(f32, 120.0) else 0.0;
        if (d < bd) {
            bd = d;
            best = r.e;
        }
    }
    return best;
}
pub fn extraRange(h: *const c.comp.Hero) f32 {
    const stacks = h.kit.dyn.perm_u;
    return if (stacks < 4) 0 else @min(250.0, 75.0 + @as(f32, @floatFromInt((stacks - 4) / 3)) * 25.0);
}
pub fn blocksDamage(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, _: c.Entity) bool {
    if (h.kit.dyn.f[5] <= 0 or c.posOf(g, dst).dist(h.kit.dyn.pt[1]) > K.r_r) return false;
    const thp = c.hp(g, dst) orelse return false;
    return thp.hp <= thp.max * 0.10 + 0.05;
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, max_hp: f32, _: f32, _: c.data.DamageType) void {
    if (h.kit.dyn.f[5] <= 0 or c.posOf(g, e).dist(h.kit.dyn.pt[1]) > K.r_r) return;
    if (c.hp(g, e)) |hp| if (hp.hp <= max_hp * 0.10 + 1.0) clampRespite(g, e, e, hp, max_hp, 0.25);
}
pub fn onDamageDealt(g: *c.Game, e: c.Entity, dst: c.Entity, h: *c.comp.Hero, _: *const c.comp.Unit, _: f32, _: c.comp.DamageFlags) void {
    if (h.kit.dyn.f[5] <= 0 or c.posOf(g, dst).dist(h.kit.dyn.pt[1]) > K.r_r) return;
    if (c.hp(g, dst)) |dhp| if (dhp.hp <= dhp.max * 0.10 + 1.0) clampRespite(g, e, dst, dhp, dhp.max, 0);
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, victim: c.Entity) void {
    const kh = c.hero(g, killer) orelse return;
    if (victim.eql(kh.kit.dyn.ent[0])) {
        kh.kit.dyn.perm_u +|= 1;
        kh.kit.dyn.ent[0] = .none;
        kh.kit.dyn.f[1] = 15.0;
    }
}
pub fn onKill(_: *c.Game, _: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind.wild() and victim.eql(kh.kit.dyn.ent[1])) {
        kh.kit.dyn.perm_u +|= 1;
        kh.kit.dyn.ent[1] = .none;
        kh.kit.dyn.f[2] = 15.0;
    }
}
pub fn modifyBasicAttack(_: *c.Game, _: c.Entity, _: *const c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    return .{ .vfx_slot = 0, .vfx_variant = 1 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const d = c.dyn(c.hero(g, e) orelse return);
    if (d.f[4] <= 0 or d.f[7] > 0 or !target.eql(d.ent[2])) return;
    d.u[1] +|= 1;
    const pos = c.posOf(g, e);
    const tp = c.posOf(g, target);
    if (d.u[1] < 3) {
        setMarker(g, e, target, 0.5, 11.0, @floatFromInt(d.u[1]), d.f[4]);
        g.emit(.{ .area = .{ .p = tp, .dir = tp.sub(pos).angle(), .radius = 85, .a = &def.abilities[2], .src = e, .variant = 2 } });
        return;
    }
    const st = c.st(g, e).?.*;
    const thp = c.hp(g, target) orelse return;
    var total = (80.0 + 30.0 * @as(f32, @floatFromInt(d.u[2] -| 1)) + bonusAd(c.hero(g, e).?, st)) + @max(0.0, thp.max - thp.hp) * (0.08 + 0.005 * @as(f32, @floatFromInt(@min(d.perm_u, 40))));
    if (thp.hp <= thp.max * (0.25 + 0.50 * st.crit)) total *= 1.5;
    setMarker(g, e, target, 0.5, 11.0, null, 0);
    d.ent[2] = .none;
    d.u[1] = 0;
    d.f[4] = 0;
    const team = c.teamOf(g, e);
    const pounce_dur = @max(0.06, pos.dist(tp) / 2100.0);
    _ = c.spawnHoming(g, e, target, &def.abilities[2], 0, .{ .start = pos, .speed = 2100.0, .dtype = .physical, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 2, .vfx_variant = 1, .size = 20 });
    spawnWolf(g, e, team, pos, tp, 900, 80, pounce_dur + 0.08, K.e_tag, 2100.0);
    d.ent[3] = target;
    d.f[8] = pounce_dur;
    d.f[9] = total;
}
fn fireQArrows(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, rank: u8) void {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const q_dmg = 40.0 + 25.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.75 * bonusAd(h, c.st(g, e).?.*);
    const search_r = 500.0 + extraRange(h);
    var picked: [3]c.Entity = @splat(.none);
    var picked_d: [3]f32 = @splat(c.std.math.floatMax(f32));
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const dist = r.get(.pos).p.dist(pos) - u.radius;
        if (dist > search_r) continue;
        const score = dist - if (u.kind == .hero) @as(f32, 120.0) else 0.0;
        const slot_i = for (0..3) |i| {
            if (score < picked_d[i]) break i;
        } else 3;
        if (slot_i < 3) {
            var j: usize = 2;
            while (j > slot_i) : (j -= 1) {
                picked[j] = picked[j - 1];
                picked_d[j] = picked_d[j - 1];
            }
            picked[slot_i] = r.e;
            picked_d[slot_i] = score;
        }
    }
    var fired_dir: f32 = if (c.pos(g, e)) |ps| ps.face else 0;
    for (picked) |tgt| if (!tgt.isNone()) {
        fired_dir = c.posOf(g, tgt).sub(pos).angle();
        _ = c.spawnHoming(g, e, tgt, &def.abilities[0], q_dmg, .{ .start = pos, .speed = 1800.0, .dtype = .physical, .vfx_slot = 0, .vfx_variant = 0, .hit_style = .dash_strike, .size = 20 });
    };
    g.emit(.{ .area = .{ .p = pos, .dir = fired_dir, .radius = 120, .a = &def.abilities[0], .src = e, .variant = 0 } });
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return slot != 2 or !findETarget(g, e, h, cursor).isNone();
}
pub fn aim(g: *c.Game, e: c.Entity, p: c.Vec2) void {
    const h = c.hero(g, e) orelse return;
    const team = c.teamOf(g, e);
    if (h.kit.dyn.f[1] > 0 or team >= 2) return;
    const best = pickHeroMark(g, team, p, 450.0);
    if (!best.isNone()) h.kit.dyn.ent[0] = best;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            _ = c.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = K.q_r, .speed = 1100.0, .wall_mode = .cross_if_landable, .arc_h = 1.05 });
            d.f[10] = 0.12;
            d.u[5] = ctx.spell.rank;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .stats, .stats = .{ .as_pct = 0.35 + 0.05 * @as(f32, @floatFromInt(d.perm_u)) }, .time = 4.0 });
            d.f[6] = 4.0;
        },
        1 => {
            const delta = ctx.cursor.sub(pos);
            const center = ctx.g.nav.snap(pos.add(delta.norm().mul(@min(delta.len(), K.w_r))));
            d.pt[0] = center;
            d.f[0] = 8.5;
            d.f[3] = 0.28;
            d.u[0] = ctx.spell.rank;
            d.u[4] = 1;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            _ = c.spawnZone(ctx.g, ctx.e, center, K.w_r, 8.5, .{ .slot = 1 });
            spawnWolf(ctx.g, ctx.e, team, pos, center, 680, 130, 8.5, K.w_tag, 1450.0);
        },
        2 => {
            const tgt = findETarget(ctx.g, ctx.e, ctx.h, ctx.cursor);
            if (tgt.isNone()) return;
            setMarker(ctx.g, ctx.e, d.ent[2], 0.5, 11.0, null, 0);
            d.ent[2] = tgt;
            d.u[1] = 0;
            d.u[2] = ctx.spell.rank;
            d.f[4] = 4.0;
            d.f[7] = @max(0.04, pos.dist(c.posOf(ctx.g, tgt)) / 2300.0);
            _ = c.spawnHoming(ctx.g, ctx.e, tgt, ctx.spell.def, 0, .{ .start = pos, .speed = 2300.0, .dtype = .physical, .no_collide = true, .blockable = false, .reflectable = false, .vfx_slot = 2, .vfx_variant = 0, .size = 20 });
        },
        3 => {
            d.pt[1] = pos;
            d.f[5] = 4.0;
            d.u[3] = ctx.spell.rank;
            d.u[6] = 0;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            _ = c.spawnZone(ctx.g, ctx.e, pos, K.r_r, 4.0, .{ .slot = 3, .charge_dur = 4.0 });
        },
        else => {},
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    c.tickDown(&d.f[1], c.dt);
    c.tickDown(&d.f[2], c.dt);
    if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) == null) d.ent[0] = .none;
    if (d.ent[0].isNone() and d.f[1] <= 0 and team < 2) d.ent[0] = pickHeroMark(g, team, pos, c.std.math.floatMax(f32));
    if (!d.ent[1].isNone() and g.aliveUnit(d.ent[1]) == null) d.ent[1] = .none;
    if (d.ent[1].isNone() and d.f[2] <= 0) {
        var best_wild: c.Entity = .none;
        var bd: f32 = c.std.math.floatMax(f32);
        var wq = g.w.query(&.{ .wild, .unit, .pos });
        while (wq.next()) |r| {
            const u = r.get(.unit);
            if (!u.alive or !isLargeWild(u.kind)) continue;
            const dist = r.get(.pos).p.dist(pos);
            if (dist < bd) {
                bd = dist;
                best_wild = r.e;
            }
        }
        d.ent[1] = best_wild;
    }
    c.tickDown(&d.f[6], c.dt);
    if (c.tickWindow(&d.f[10])) {
        const rank = d.u[5];
        d.u[5] = 0;
        if (rank > 0) fireQArrows(g, e, h, rank);
    }
    if (c.tickWindow(&d.f[7]) and !d.ent[2].isNone() and g.aliveUnit(d.ent[2]) != null) {
        _ = c.applyCc(g, e, d.ent[2], .slow, 1.0, 0.30);
        setMarker(g, e, d.ent[2], 0.5, 11.0, 10.0, d.f[4]);
        const tp = c.posOf(g, d.ent[2]);
        g.emit(.{ .area = .{ .p = tp, .dir = tp.sub(pos).angle(), .radius = 95, .a = &def.abilities[2], .src = e, .variant = 0 } });
    }
    if (c.tickWindow(&d.f[8])) {
        c.summon.killOldest(g, e, K.e_tag, 0);
        if (!d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) {
            const tp = c.posOf(g, d.ent[3]);
            g.hit(.{ .src = e, .dst = d.ent[3], .amount = d.f[9], .dtype = .physical, .flags = .{ .ability = true }, .style = .bolt_phys });
            g.emit(.{ .area = .{ .p = tp, .dir = tp.sub(pos).angle(), .radius = 125, .a = &def.abilities[2], .src = e, .variant = 1 } });
        }
        d.ent[3] = .none;
        d.f[9] = 0;
    }
    if (d.f[4] > 0) {
        d.f[4] -= c.dt;
        if (d.f[4] <= 0 or g.aliveUnit(d.ent[2]) == null) {
            setMarker(g, e, d.ent[2], 0.5, 11.0, null, 0);
            d.f[4] = 0;
            d.f[7] = 0;
            d.u[1] = 0;
            d.ent[2] = .none;
        }
    }
    if (d.f[0] > 0) {
        d.f[0] -= c.dt;
        d.f[3] -= c.dt;
        const tgt = c.nearestEnemy(g, e, d.pt[0], K.w_r);
        const wolf_opt = c.summon.findOwned(g, e, K.w_tag);
        if (wolf_opt) |we| if (c.ord(g, we)) |wo| {
            wo.* = if (!tgt.isNone()) (if (c.posOf(g, we).dist(c.posOf(g, tgt)) > 95.0) .{ .kind = .move, .point = c.posOf(g, tgt) } else .{}) else .{ .kind = .move, .point = d.pt[0].add(c.Vec2.fromAngle(g.time * 1.8).mul(K.w_r * 0.45)) };
        };
        if (d.f[3] <= 0 and d.f[0] > 0) {
            d.f[3] = 0.75;
            if (!tgt.isNone()) {
                const st = c.st(g, e).?.*;
                const thp = c.hp(g, tgt).?;
                const tp = c.posOf(g, tgt);
                if (wolf_opt) |we| if (c.posOf(g, we).dist(tp) > 75.0) {
                    _ = c.dashUnit(g, we, .{ .cursor = tp, .range = K.w_r, .speed = 1350.0, .wall_mode = .free });
                };
                const base = 25.0 + 5.0 * @as(f32, @floatFromInt(d.u[0] -| 1));
                const dmg = base + 0.20 * bonusAd(h, st) + 0.20 * st.ap + (0.015 + 0.005 * @as(f32, @floatFromInt(@min(d.perm_u, 20)))) * thp.hp;
                g.hit(.{ .src = e, .dst = tgt, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                const bite_dir = if (wolf_opt) |we| tp.sub(c.posOf(g, we)).angle() else tp.sub(d.pt[0]).angle();
                g.emit(.{ .area = .{ .p = tp, .dir = bite_dir, .radius = 95, .a = &def.abilities[1], .src = e, .variant = 0 } });
            }
        }
        if (d.f[0] <= 0) {
            d.f[0] = 0;
            d.u[4] = 0;
            g.fields.clearSlot(g, e, 1);
            c.summon.killOldest(g, e, K.w_tag, 0);
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = K.w_r, .a = &def.abilities[1], .src = e, .variant = 1 } });
        }
    }
    if (d.f[5] > 0) {
        d.f[5] -= c.dt;
        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |r| {
            const u = r.get(.unit);
            if (!u.alive or u.kind.structure() or r.get(.pos).p.dist(d.pt[1]) > K.r_r) continue;
            const hp = r.get(.health);
            clampRespite(g, e, r.e, hp, hp.max, 0.20);
        }
        if (d.f[5] <= 1.2 and d.f[5] > 0 and d.u[6] == 0) {
            d.u[6] = 1;
            g.emit(.{ .area = .{ .p = d.pt[1], .dir = 0, .radius = K.r_r * 0.55, .a = &def.abilities[3], .src = e, .variant = 2 } });
        }
        if (d.f[5] <= 0) {
            d.f[5] = 0;
            d.u[6] = 0;
            g.fields.clearSlot(g, e, 3);
            const heal_amt = 225.0 + 75.0 * @as(f32, @floatFromInt(d.u[3] -| 1));
            var hq = g.w.query(&.{ .unit, .pos, .health });
            while (hq.next()) |r| {
                const u = r.get(.unit);
                const rp = r.get(.pos).p;
                if (!u.alive or u.kind.structure() or rp.dist(d.pt[1]) > K.r_r) continue;
                setMarker(g, e, r.e, 41.5, 42.5, null, 0);
                _ = c.healUnit(g, e, r.e, heal_amt);
                g.emit(.{ .area = .{ .p = rp, .dir = 0, .radius = 85, .a = &def.abilities[3], .src = e, .variant = 1 } });
            }
            g.emit(.{ .area = .{ .p = d.pt[1], .dir = 0, .radius = K.r_r, .a = &def.abilities[3], .src = e, .variant = 0 } });
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (my_hp.hp < my_hp.max * 0.28 and ctx.dist <= K.r_r) ctx.cast(ctx.p) else false,
        1 => if (ctx.dist <= K.w_r + 150) blk: {
            const d = ctx.tp.sub(ctx.p);
            break :blk ctx.cast(ctx.p.add(d.norm().mul(@min(d.len(), K.w_r * 0.85))));
        } else false,
        2 => c.aiTarget(ctx, K.e_r + extraRange(ctx.h) * 0.9),
        0 => if (ctx.dist <= ctx.st.range + extraRange(ctx.h) + 250) blk: {
            const lead = ctx.tp.add(ctx.vel.mul(0.15));
            break :blk ctx.cast(if (ctx.dist > ctx.st.range) lead else ctx.p.add(c.Vec2.init(-(lead.y - ctx.p.y), lead.x - ctx.p.x).norm().mul(K.q_r)));
        } else false,
        else => false,
    };
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
fn kinRig(fx: f32) !c.Rig {
    var r = try c.Rig.init(.kindred);
    r.maxFoe();
    r.foeAt(fx, 7000);
    r.run(0.05);
    r.fullMp();
    return r;
}
fn hasField(r: *const c.Rig, slot: u8) bool {
    for (r.g.fields.list) |fld| if (fld.kind == .ground_zone and fld.owner.eql(r.me) and fld.slot == slot and fld.left > 0) return true;
    return false;
}

test "Kindred Passive: Mark of the Kindred grants stacks on marked kill and increases attack range" {
    var r = try kinRig(6700);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    try expect(extraRange(h) == 0 and h.kit.dyn.ent[0].eql(r.foe));
    r.g.hit(.{ .src = r.me, .dst = r.foe, .amount = r.foeHp(r.foe) + 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.05);
    try expect(h.kit.dyn.perm_u == 1);
    const monster = r.g.spawnMonster(.blue_buff, .{ .x = 6650, .y = 7000 }, 0, 0);
    r.tick();
    h.kit.dyn.f[2] = 0;
    h.kit.dyn.ent[1] = .none;
    r.run(0.05);
    try expect(h.kit.dyn.ent[1].eql(monster));
    r.g.hit(.{ .src = r.me, .dst = monster, .amount = r.foeHp(monster) + 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.05);
    try expect(h.kit.dyn.perm_u == 2);
    h.kit.dyn.perm_u = 4;
    try expect(extraRange(h) == 75);
    h.kit.dyn.perm_u = 25;
    try expect(extraRange(h) == 250);
}
test "Kindred Q: Dance of Arrows dashes, fires arrows, and grants AS buff" {
    var r = try kinRig(6780);
    defer r.deinit();
    const base_as = c.st(r.g, r.me).?.as_pct;
    const hp0 = r.foeHp(r.foe);
    const p0 = r.myPos();
    go(&r, 0, .{ .x = 6650, .y = 7000 }, 0.5);
    try expect(r.myPos().x > p0.x + 150 and r.foeHp(r.foe) < hp0 and c.st(r.g, r.me).?.as_pct >= base_as + 0.34);
}
test "Kindred W: Wolf's Frenzy creates zone and Wolf attacks enemies inside" {
    var r = try kinRig(6700);
    defer r.deinit();
    r.stop();
    const hp0 = r.foeHp(r.foe);
    go(&r, 1, .{ .x = 6700, .y = 7000 }, 1.0);
    try expect(c.dynConst(c.hero(r.g, r.me).?).f[0] > 7.0 and c.summon.findOwned(r.g, r.me, K.w_tag) != null and hasField(&r, 1) and r.foeHp(r.foe) < hp0);
}
test "Kindred E: Mounting Dread slows and 3rd attack triggers Wolf pounce damage" {
    var r = try kinRig(6750);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const fhp = c.hp(r.g, r.foe).?;
    fhp.hp = fhp.max * 0.75;
    go(&r, 2, r.foePos(), 0.35);
    try expect(r.hasBuff(r.foe, .slow) and h.kit.dyn.ent[2].eql(r.foe));
    const hp_before = fhp.hp;
    r.attack(r.foe);
    r.run(3.0);
    r.stop();
    try expect(h.kit.dyn.f[4] == 0 and h.kit.dyn.f[8] == 0 and fhp.hp < hp_before - 250.0);
}
test "Kindred R: Lamb's Respite prevents dropping below 10% HP and heals on expiry" {
    var r = try kinRig(6600);
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    go(&r, 3, r.myPos(), 0.25);
    try expect(h.kit.dyn.f[5] > 3.0 and hasField(&r, 3));
    const php = c.hp(r.g, r.me).?;
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = php.max * 2.0, .dtype = .true_damage, .flags = .{ .ability = true } });
    r.run(0.1);
    try expect(c.unit(r.g, r.me).?.alive and php.hp >= php.max * 0.10 - 1.0);
    const hp_at_floor = php.hp;
    r.run(4.0);
    try expect(h.kit.dyn.f[5] == 0 and php.hp > hp_at_floor + 300.0);
}
