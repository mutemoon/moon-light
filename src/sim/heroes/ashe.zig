const c = @import("common.zig");

const K = .{ .hawk = @as(u8, 42), .arrived = @as(u8, 43), .hawk_r = @as(f32, 1000), .r_hw = @as(f32, 130), .r_splash = @as(f32, 400) };

pub const def: c.data.HeroDef = .{
    .name = "艾希",
    .title = "寒冰射手",
    .role = "射手",
    .lore = "弗雷尔卓德的寒冰射手，以霜冻箭矢与全图视野掌控战场节奏。",
    .passive = .{ "冰霜射击", "普攻与技能施加2秒霜冻减速（20%–31%）；普攻对霜冻目标造成受暴击率加成的额外物理伤害，暴击不造成额外暴击伤害但使减速翻倍并在1秒内衰减。" },
    .base = .{ .hp = 610, .mp = 280, .hp_regen = 0.7, .mp_regen = 1.4, .ad = 59, .armor = 26, .mr = 30, .attack_speed = 0.658, .ms = 325, .range = 600 },
    .per = .{ .hp = 105.82, .mp = 36.37, .hp_regen = 0.114, .mp_regen = 0.136, .ad = 3.61, .armor = 4.78, .mr = 1.35, .as_pct = 0.033 },
    .projectile_speed = 2000,
    .visual_base = .irelia,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .botrk, .bloodthirster, .bastionbreaker },
    .abilities = .{
        .{ .name = "集中火力", .desc = "普攻叠满4层专注后可激活，6秒内获得攻速加成并每次普攻射出5支箭矢。", .kind = .special, .style = .buff_haste, .cd = 0.5, .mana = 30, .range = 600, .buff_dur = 6.0 },
        .{ .name = "万箭齐发", .desc = "向扇形区域发射7–11支箭矢，对命中敌人造成物理伤害并施加暴击霜冻减速。", .kind = .special, .style = .bolt_phys, .cd = 18, .cd_per = 3.5, .mana = 75, .dmg = 60, .dmg_per = 35, .dtype = .physical, .range = 1200, .radius = 20, .speed = 2000, .windup = 0.25, .recover = 0.05, .cc = .slow, .cc_amt = 0.40, .cc_dur = 2.0 },
        .{ .name = "猎鹰之眼", .desc = "向全图任意地点释放猎鹰，沿途揭示区域并在终点提供5秒视野（最多2层充能）。", .kind = .special, .style = .summon_cast, .cd = 0.5, .mana = 0, .range = 15000, .radius = 1000, .windup = 0.25, .recover = 0.05 },
        .{ .name = "魔法水晶箭", .desc = "向全图方向射出冰晶巨箭，命中首名敌方英雄时碎裂并造成1–3.5秒眩晕与范围减速伤害。", .kind = .special, .style = .ult_control, .cd = 100, .cd_per = 20, .mana = 100, .dmg = 200, .dmg_per = 200, .ap = 1.2, .dtype = .magic, .range = 15000, .radius = 400, .speed = 1800, .windup = 0.25, .recover = 0.05, .cc = .stun, .cc_dur = 2.0 },
    },
};

fn frostSlow(level: u8, crit: bool) f32 {
    return if (crit) c.effect.levelLerp(level, 0.40, 0.6235) else c.effect.levelLerp(level, 0.20, 0.3118);
}
fn applyFrost(g: *c.Game, src: c.Entity, dst: c.Entity, h: *const c.comp.Hero, is_crit: bool, dur_tag: f32) void {
    if (!c.applyCc(g, src, dst, .slow, 2.0, frostSlow(h.level, is_crit))) return;
    if (is_crit or dur_tag > 0) if (c.buf(g, dst)) |b| for (&b.list) |*x| if (x.kind == .slow and x.src.eql(src)) {
        x.dur = if (dur_tag > 0) dur_tag else 1.0;
        break;
    };
}
fn syncHawkCharges(h: *c.comp.Hero, st: c.data.Stats) void {
    if (h.rank[2] == 0) return;
    const recharge = (90.0 - 10.0 * @as(f32, @floatFromInt(h.rank[2] -| 1))) * 100.0 / (100.0 + st.haste);
    if (h.kit.dyn.u[5] == 0) c.spellbook.initCharges(h, 2, 2, recharge, 2) else if (h.kit.dyn.u[5] != h.rank[2]) {
        h.spell.charges[2].recharge = @max(0.1, recharge);
        if (h.spell.charges[2].timer > recharge) h.spell.charges[2].timer = recharge;
    }
    h.kit.dyn.u[5] = h.rank[2];
}
fn crystalArrowProj(g: *c.Game, e: c.Entity, r_ability: *const c.data.Ability, sync: ?struct { p: c.Vec2, ang: f32 }) void {
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(e) and p.ability == r_ability) {
            if (sync) |s| {
                const ps = r.get(.pos);
                ps.p = s.p;
                ps.face = s.ang;
                return;
            }
            g.w.kill(r.e);
        }
    }
}
fn stopArrow(g: *c.Game, e: c.Entity, d: *c.kits.DynState, ra: *const c.data.Ability) void {
    d.u[3] = 0;
    crystalArrowProj(g, e, ra, null);
}
fn tickHawks(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) void {
    const team = c.teamOf(g, e);
    const e_ability = c.abilityOf(h, 2);
    var q = g.w.query(&.{ .summon, .pos, .order, .unit });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(e) or (s.tag != K.hawk and s.tag != K.arrived)) continue;
        const ps = r.get(.pos);
        const dest = r.get(.order).point;
        const delta = dest.sub(ps.p);
        const dist = delta.len();
        if (dist > 5.0) {
            ps.p = ps.p.add(delta.norm().mul(@min(dist, 2000 * c.dt)));
            ps.face = delta.angle();
        }
        if (ps.p.dist(dest) <= 5.0 and s.leash > 0) {
            ps.p = dest;
            s.leash = 0;
            s.tag = K.arrived;
            g.emit(.{ .area = .{ .p = dest, .dir = ps.face, .radius = K.hawk_r, .a = e_ability, .src = e } });
        }
        var eq = g.w.query(&.{ .unit, .pos });
        while (eq.next()) |er| if (er.get(.unit).alive and er.get(.unit).team != team and er.get(.pos).p.dist(ps.p) <= K.hawk_r) {
            er.get(.unit).reveal = @max(er.get(.unit).reveal, 0.5);
        };
    }
}
fn tickCrystalArrow(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[3] == 0) return;
    const u = c.unit(g, e) orelse {
        d.u[3] = 0;
        return;
    };
    const r_ability = c.abilityOf(h, 3);
    const step = @min(@as(f32, 2100), 1500 + d.f[4] * 300.0) * c.dt;
    const from = d.pt[1];
    const dir = d.pt[2];
    const next = from.add(dir.mul(step));
    d.f[4] += c.dt;
    d.f[5] += step;
    d.pt[1] = next;
    crystalArrowProj(g, e, r_ability, .{ .p = next, .ang = dir.angle() });
    if (g.fields.checkProjectile(u.team, from, next, K.r_hw)) |fhit| if (fhit.kind == .block_proj or fhit.kind == .intercept_first_proj) {
        g.emit(.{ .proj_interact = .{ .p = from, .src = e, .dst = fhit.field_owner, .kind = if (fhit.kind == .block_proj) .block else .intercept } });
        return stopArrow(g, e, d, r_ability);
    };
    var hit_hero: c.Entity = .none;
    var best_proj: f32 = c.std.math.floatMax(f32);
    var hq = g.w.query(&.{ .unit, .pos, .health });
    while (hq.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind != .hero or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (c.Vec2.segDist(tp, from, next) > K.r_hw + tu.radius) continue;
        const d_along = tp.sub(from).dot(dir);
        if (d_along < best_proj) {
            best_proj = d_along;
            hit_hero = r.e;
        }
    }
    if (!hit_hero.isNone()) {
        stopArrow(g, e, d, r_ability);
        const hit_pos = c.posOf(g, hit_hero);
        const r_dmg = d.f[6];
        d.ent[0] = hit_hero;
        g.hit(.{ .src = e, .dst = hit_hero, .amount = r_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = r_ability.style });
        _ = c.applyCc(g, e, hit_hero, .stun, c.std.math.clamp(1.0 + d.pt[0].dist(hit_pos) / 1120.0, 1.0, 3.5), 1.0);
        applyFrost(g, e, hit_hero, h, false, 0);
        if (c.unit(g, hit_hero)) |hu| hu.reveal = @max(hu.reveal, 1.0);
        for (c.effect.queryCircle(g, e, u.team, hit_pos, K.r_splash, .{ .exclude = hit_hero }).slice()) |sdst| {
            g.hit(.{ .src = e, .dst = sdst, .amount = r_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = r_ability.style });
            applyFrost(g, e, sdst, h, false, 0);
        }
        g.emit(.{ .area = .{ .p = hit_pos, .dir = dir.angle(), .radius = K.r_splash, .a = r_ability, .src = e } });
        return;
    }
    if (next.x < -400 or next.x > 15200 or next.y < -400 or next.y > 15200 or d.f[5] > 22000) stopArrow(g, e, d, r_ability);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 1 and h.rank[1] > 0) return 75.0 - 5.0 * @as(f32, @floatFromInt(h.rank[1] -| 1));
    return c.abilityOf(h, slot).mana;
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return if (slot == 0) h.kit.dyn.f[0] <= 0 and h.kit.dyn.stacks.count >= 4 else true;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.kit.dyn.f[0] > 0) s.as_pct += 0.10 + 0.10 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.kit.dyn.u[0])));
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    syncHawkCharges(h, c.st(g, e).?.*);
    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - c.dt) else if (c.tickWindow(&d.stacks.timer) and d.stacks.count > 0) {
        d.stacks.count -= 1;
        d.stacks.timer = if (d.stacks.count > 0) 1.0 else 0;
    }
    if (c.tickWindow(&d.f[3])) {
        d.f[2] = 0;
        d.ent[1..3].* = .{ .none, .none };
    }
    if (d.u[6] > 0) {
        d.f[1] -= c.dt;
        while (d.u[6] > 0 and d.f[1] <= 0) {
            const target = d.ent[3];
            const u = if (g.aliveUnit(target) != null) c.unit(g, e) else null;
            if (u == null) {
                d.u[6] = 0;
                break;
            }
            const p = c.posOf(g, e);
            _ = c.spawnHoming(g, e, target, c.abilityOf(h, 0), 0, .{ .start = p.add(c.dirTo(p, c.posOf(g, target)).mul(u.?.radius + 8.0)), .speed = def.projectile_speed, .dtype = .physical, .flags = .{}, .size = 20, .blockable = false, .reflectable = false, .no_collide = true, .curve = ([4]f32{ -26.0, 26.0, -52.0, 52.0 })[d.u[7] & 3] });
            d.u[7] +%= 1;
            d.u[6] -= 1;
            d.f[1] += 0.018;
        }
    }
    const norm_s = frostSlow(h.level, false);
    const crit_s = frostSlow(h.level, true);
    var bq = g.w.query(&.{ .buffs, .unit });
    while (bq.next()) |r| if (r.get(.unit).alive) for (&r.get(.buffs).list) |*x| if (x.kind == .slow and x.src.eql(e) and x.dur > 0) {
        if (x.time > 1.0) x.value = @min(x.value, norm_s + (crit_s - norm_s) * @min(1.0, x.time - 1.0)) else {
            x.value = norm_s;
            x.dur = 0;
        }
    };
    tickHawks(g, e, h);
    tickCrystalArrow(g, e, h);
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const st = c.st(g, e).?.*;
    const is_struct = if (c.unit(g, target)) |u| u.kind.structure() else false;
    const is_crit = st.crit > 0 and g.prng.random().float(f32) < st.crit;
    h.kit.dyn.u[2] = @intFromBool(is_crit);
    var frosted = false;
    if (c.buf(g, target)) |b| {
        for (b.list) |x| frosted = frosted or (x.kind == .slow and x.src.eql(e) and x.time > 0);
    }
    const frost_mult: f32 = if (!is_struct and frosted) 1.0 + 0.20 + st.crit * (0.75 + st.crit_dmg) else 1.0;
    var bonus: f32 = (frost_mult - 1.0) * st.ad;
    var variant: u8 = 1;
    if (h.kit.dyn.f[0] > 0) {
        bonus = (5.0 * (0.205 + 0.015 * @as(f32, @floatFromInt(@max(@as(u8, 1), h.kit.dyn.u[0])))) * (if (is_struct) 1.0 else frost_mult) - 1.0) * st.ad;
        variant = 0;
    }
    return .{ .bonus = bonus, .force_crit = st.crit > 0, .crit_mult = if (st.crit > 0) 1.0 else 0.0, .hit_style = .buff_haste, .vfx_slot = 0, .vfx_variant = variant };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    if (h.kit.dyn.f[0] <= 0) return;
    h.kit.dyn.u[6..8].* = .{ 4, 0 };
    h.kit.dyn.f[1] = 0.018;
    h.kit.dyn.ent[3] = target;
    const ps = c.posOf(g, e);
    g.emit(.{ .area = .{ .p = ps, .dir = c.dirTo(ps, c.posOf(g, target)).angle(), .radius = 120, .a = c.abilityOf(h, 0), .src = e } });
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (tu.kind.structure()) return;
    const d = c.dyn(h);
    if (flags.basic) {
        if (!flags.proc and d.f[0] <= 0) _ = d.stacks.add(4, 4.0);
        return applyFrost(g, src, dst, h, d.u[2] != 0, 0);
    }
    if (!flags.ability or flags.proc) return;
    if (dst.eql(d.ent[0])) {
        d.ent[0] = .none;
        return;
    }
    if (d.f[3] > 0) for (d.ent[1..3]) |he| if (he.eql(dst)) return;
    if (c.buf(g, dst)) |b| for (b.list) |x| if (x.kind == .slow and x.src.eql(src) and x.dur > 1.01 and x.time > 1.35) return;
    d.ent[1 + (d.u[1] % 2)] = dst;
    d.u[1] +%= 1;
    if (d.f[2] > 0) g.hit(.{ .src = src, .dst = dst, .amount = d.f[2], .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = c.abilityOf(h, 1).style });
    applyFrost(g, src, dst, h, tu.kind == .hero, 1.02);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const rank = ctx.spell.rank;
    const pos = c.posOf(ctx.g, ctx.e);
    const u = c.unit(ctx.g, ctx.e).?;
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.slot) {
        0 => {
            d.stacks = .{};
            d.f[0] = ctx.spell.def.buff_dur;
            d.u[0] = rank;
            if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
        },
        1 => {
            const count: usize = 6 + @as(usize, rank);
            const spread = c.std.math.degreesToRadians(([5]f32{ 27.75, 37.0, 37.0, 46.25, 46.25 })[c.rankIdx(rank, 5)]);
            const base_ang = dir.angle();
            d.f[2..4].* = .{ c.manaLinear(rank, 60.0, 35.0) + @max(0.0, ctx.stats.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(ctx.h.level -| 1)))), 0.70 };
            d.ent[1..3].* = .{ .none, .none };
            const w_ability = c.abilityOf(ctx.h, 1);
            for (0..count) |i| {
                const adir = c.Vec2.fromAngle(base_ang + (if (count > 1) @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(count - 1)) - 0.5 else 0.0) * spread);
                _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, w_ability, 0, .{ .start = pos.add(adir.mul(u.radius + 44.0)), .dir = adir, .dtype = .physical, .pierce = false, .size = 24 });
            }
        },
        2 => {
            const dest = c.Vec2.init(c.std.math.clamp(ctx.cursor.x, 100.0, 14700.0), c.std.math.clamp(ctx.cursor.y, 100.0, 14700.0));
            _ = ctx.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = pos, .prev = pos, .face = dir.angle(), .prev_face = dir.angle() }, .unit = c.comp.Unit{ .kind = .summon, .team = u.team, .radius = 1 }, .health = c.comp.Health{ .hp = 1, .max = 1 }, .mover = c.comp.Mover{ .dash_t = 1e6 }, .order = c.comp.Order{ .point = dest }, .buffs = c.comp.Buffs{}, .summon = c.summon.Comp{ .owner = ctx.e, .kind = .soldier, .ttl = pos.dist(dest) / 2000 + 5.0, .untargetable = true, .tag = K.hawk } });
        },
        3 => {
            const start = pos.add(dir.mul(u.radius));
            d.u[3..5].* = .{ 1, rank };
            d.pt[0..3].* = .{ pos, start, dir };
            d.f[4..7].* = .{ 0, 0, ctx.dmg };
            const r_ability = c.abilityOf(ctx.h, 3);
            crystalArrowProj(ctx.g, ctx.e, r_ability, null);
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, r_ability, 0, .{ .start = start, .dir = dir, .speed = 0, .range = 22000, .width = K.r_hw, .pierce = true, .blockable = false, .reflectable = false, .no_collide = true, .size = 64 });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    return switch (ctx.slot) {
        0 => if (canCast(ctx.g, ctx.e, ctx.h, 0, ctx.p)) c.aiSelf(ctx, ctx.st.range + 150) else false,
        1 => c.aiLead(ctx, 1150, 0.2),
        3 => if (ctx.ehp.hp < ctx.ehp.max * 0.85 or ctx.dist > 500) c.aiLead(ctx, 2800, 0.25) else false,
        else => false,
    };
}

test "ashe kit" {
    var r = try c.Rig.init(.ashe);
    defer r.deinit();
    const t = c.std.testing;
    r.maxFoe();
    r.foeAt(6900, 7000);
    const ashe_h = c.hero(r.g, r.me).?;
    const hp_before = r.foeHp(r.foe);
    r.cast(1, r.foePos());
    r.run(0.7);
    try t.expect(r.foeHp(r.foe) < hp_before and r.hasBuff(r.foe, .slow));
    for (0..360) |_| {
        if (ashe_h.kit.dyn.stacks.count >= 4) break;
        r.attack(r.foe);
        r.tick();
    }
    try t.expect(ashe_h.kit.dyn.stacks.count == 4);
    r.cast(0, r.myPos());
    r.tick();
    const q_mod = modifyBasicAttack(r.g, r.me, ashe_h, r.foe);
    try t.expect(ashe_h.kit.dyn.f[0] > 0 and q_mod.vfx_slot == 0 and q_mod.hit_style == .buff_haste);
    r.attack(r.foe);
    var q_flurry_projs: usize = 0;
    for (0..60) |_| {
        r.tick();
        var pq = r.g.w.query(&.{.proj});
        var cur: usize = 0;
        while (pq.next()) |pr| cur += @intFromBool(pr.get(.proj).src.eql(r.me) and pr.get(.proj).ability == c.abilityOf(ashe_h, 0));
        q_flurry_projs = @max(q_flurry_projs, cur);
        if (q_flurry_projs >= 4) break;
    }
    r.stop();
    r.g.events.clearRetainingCapacity();
    const far_pt = c.Vec2.init(11000, 11000);
    r.cast(2, far_pt);
    r.run(3.8);
    var e_area = false;
    for (r.g.events.items) |ev| e_area = e_area or (ev == .area and c.std.mem.eql(u8, ev.area.a.name, def.abilities[2].name));
    try t.expect(q_flurry_projs >= 4 and r.g.inSight(0, far_pt) and e_area);
    r.g.events.clearRetainingCapacity();
    r.foeAt(8400, 7000);
    r.cast(3, r.foePos());
    r.run(1.8);
    var r_area = false;
    for (r.g.events.items) |ev| r_area = r_area or (ev == .area and c.std.mem.eql(u8, ev.area.a.name, def.abilities[3].name));
    try t.expect(r.hasBuff(r.foe, .stun) and r_area);
}
