const c = @import("common.zig");

const K = .{ .q_r = 625.0, .q_spd = 2600.0, .e_r = 1000.0, .e_rad = 360.0, .r_rad = 580.0 };

pub const def: c.data.HeroDef = .{
    .name = "普朗克",
    .title = "海洋之灾",
    .role = "战士",
    .lore = "盘踞比尔吉沃特的狠辣船长，以火药桶连锁爆破战场，并用加农炮弹幕支援全图。",
    .passive = .{ "火药试炼", "周期性强化近战普攻，在2秒内造成额外真实伤害并获得移速加成；引爆火药桶立即重置冷却。" },
    .base = .{ .hp = 630, .mp = 280, .hp_regen = 1.2, .mp_regen = 1.6, .ad = 64, .armor = 31, .mr = 32, .attack_speed = 0.658, .ms = 345, .range = 125 },
    .per = .{ .hp = 119, .hp_regen = 0.124, .mp = 62.2, .mp_regen = 0.146, .ad = 4.35, .armor = 4.89, .mr = 2.13, .as_pct = 0.032 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .trinity_force, .ionian_boots, .infinity_edge, .spear_shojin, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{ .name = "枪火谈判", .desc = "发射可暴击并触发攻击特效的子弹造成10–130(+100%AD)物理伤害；击杀目标掠夺额外金币与银蛇币，可引爆火药桶。", .kind = .special, .style = .bolt_phys, .cd = 4, .mana = 50, .dmg = 10, .dmg_per = 30, .ad = 1.0, .dtype = .physical, .range = K.q_r, .radius = 35, .speed = K.q_spd, .windup = 0.25, .recover = 0.05 },
        .{ .name = "坏血病疗法", .desc = "大口吞食柑橘，立即解除自身所有控制效果并回复45–145(+90%AP)(+13%已损失生命值)生命值。", .kind = .special, .style = .mend, .cd = 22, .cd_per = 2, .mana = 60, .windup = 0.25, .recover = 0.05 },
        .{ .name = "火药桶", .desc = "放置持续25秒的火药桶（最多3层充能）；由普朗克引爆时连锁爆炸，忽略40%护甲、减速40–80%并对英雄造成额外伤害。", .kind = .special, .style = .zone_phys, .cd = 0.25, .mana = 0, .range = K.e_r, .radius = K.e_rad, .windup = 0.25, .recover = 0.05 },
        .{ .name = "加农炮弹幕", .desc = "在全地图任意位置召唤持续8秒的12波加农炮轰炸，每波造成40–100(+10%AP)魔法伤害并减速30%。", .kind = .special, .style = .ult_control, .cd = 160, .cd_per = 20, .mana = 100, .dmg = 40, .dmg_per = 30, .ap = 0.1, .dtype = .magic, .range = 25000, .radius = K.r_rad, .windup = 0.25, .recover = 0.05 },
    },
};

fn ensureCharges(h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0 or h.spell.charges[2].max <= 1) {
        d.u[0] = 1;
        c.spellbook.initCharges(h, 2, 3, 14.0, 3);
    }
}
fn cleanseAndHeal(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) void {
    const b = c.buf(g, e) orelse return;
    for ([_]c.comp.BuffKind{ .slow, .root, .grounded, .silence, .disarm, .blind, .stun, .knockup, .fear, .charm, .taunt, .suppress, .polymorph }) |k| b.remove(k);
    const hp = c.hp(g, e) orelse return;
    const st = c.st(g, e).?.*;
    const flat: f32 = 45.0 + 25.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5)));
    _ = c.healUnit(g, e, e, flat + 0.90 * st.ap + 0.13 * @max(0.0, hp.max - hp.hp));
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 130, .a = &def.abilities[1], .src = e } });
}
fn spawnBarrageWave(g: *c.Game, e: c.Entity, center: c.Vec2, wave_idx: u8) void {
    const salvo_n: usize = if (wave_idx % 2 == 0) 3 else 2;
    const base_ang = @as(f32, @floatFromInt(wave_idx)) * 2.3999632;
    for (0..salvo_n) |si| {
        const ang = base_ang + @as(f32, @floatFromInt(si)) * (c.std.math.tau / @as(f32, @floatFromInt(salvo_n)));
        const frac: f32 = if (si == 0 and wave_idx % 2 == 0) 0.22 else 0.42 + 0.36 * @as(f32, @floatFromInt((si + wave_idx) % 3)) / 2.0;
        const p = center.add(c.Vec2.fromAngle(ang).mul(K.r_rad * frac));
        g.fx(p, .{ .kind = .sky_drop, .dur = 0.24, .to = p.add(c.Vec2.fromAngle(base_ang + 2.3).mul(160.0)), .up = 10.5, .radius = 30, .color = c.style.vfx_pal.flame });
        g.emit(.{ .area = .{ .p = p, .dir = ang, .radius = 165, .a = &def.abilities[3], .src = e, .variant = 2 } });
    }
}
fn hitBarrel(g: *c.Game, e: c.Entity, h: *c.comp.Hero, idx: usize, trigger_dmg: f32, via_q: bool) void {
    if (idx >= g.fields.list.len) return;
    const b = &g.fields.list[idx];
    if (b.kind != .barrel) return;
    if (b.hp_ticks > 1) {
        b.hp_ticks -= 1;
        return;
    }
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const e_rank = h.rank[2];
    const hero_bonus: f32 = if (e_rank > 0) 75.0 + 20.0 * @as(f32, @floatFromInt(c.rankIdx(e_rank, 5))) else 0.0;
    const slow_amt: f32 = if (e_rank > 0) 0.40 + 0.10 * @as(f32, @floatFromInt(c.rankIdx(e_rank, 5))) else 0.40;
    const a = &def.abilities[2];
    const start_len = g.damage.items.len;
    g.fields.detonateBarrelEx(g, idx, e, trigger_dmg, 0.25, a);
    for (g.damage.items[start_len..]) |*ev| {
        const tu = c.unit(g, ev.dst) orelse continue;
        if (tu.kind == .hero) ev.amount += hero_bonus;
        if (c.st(g, ev.dst)) |dst_st| {
            const norm = @max(0.0, dst_st.armor * (1.0 - st.armor_pen) - st.lethality);
            const ig = @max(0.0, dst_st.armor * (1.0 - st.armor_pen) * 0.60 - st.lethality);
            ev.amount *= (100.0 + norm) / (100.0 + ig);
        }
        ev.style = a.style;
        _ = c.applyCc(g, e, ev.dst, .slow, 2.0, slow_amt);
    }
    d.f[0] = 0;
    d.u[2] = 1;
    c.addMs(g, e, c.effect.levelLerp(h.level, 0.15, 0.3176), 2.0, false);
    if (via_q) d.f[4] = 0.65;
}
fn trySwingBarrel(g: *c.Game, e: c.Entity, h: *c.comp.Hero, idx: usize, stop_ord: bool) bool {
    const bp = g.fields.list[idx].p;
    const at = c.atk(g, e).?;
    if (c.posOf(g, e).dist(bp) > c.st(g, e).?.range + 110.0 or at.cd > 0) return false;
    c.dyn(h).u[1] = 0;
    if (stop_ord) {
        if (c.ord(g, e)) |o| o.* = .{};
        if (c.mov(g, e)) |m| c.movement.stop(m);
    }
    const st = c.st(g, e).?.*;
    const pos = c.pos(g, e).?;
    pos.face = bp.sub(pos.p).angle();
    at.cd = st.attackPeriod();
    at.windup = 0;
    at.anim = 1.0;
    hitBarrel(g, e, h, idx, c.combat.swing(g, e, 0).dmg, false);
    return true;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 0) return 50.0 - 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5)));
    if (slot == 1) return 60.0 + 10.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5)));
    return c.slotMana(h, slot);
}
pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] <= 0;
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const d = c.dyn(h);
    if (d.f[0] > 0) return;
    const tu = c.unit(g, target) orelse return;
    d.f[0] = 15.0;
    d.u[2] = 0;
    c.addMs(g, e, c.effect.levelLerp(h.level, 0.15, 0.3176), 2.0, false);
    const bad = @max(0.0, c.st(g, e).?.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1))));
    const base_true = c.effect.levelLerp(h.level, 50.0, 273.53) + bad;
    d.ent[0] = target;
    d.f[1] = 2.0;
    d.f[2] = (if (tu.kind.structure()) base_true * 0.5 else base_true) / 2.0;
    if (!tu.kind.structure()) c.addBuff(g, target, .{ .kind = .burn, .value = 0, .time = 2.0, .src = e });
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    const d = c.dyn(h);
    const b_idx = g.fields.findNearestBarrel(e, p, 95.0) orelse {
        d.u[1] = 0;
        return false;
    };
    if (trySwingBarrel(g, e, h, b_idx, false)) return true;
    d.u[1] = 1;
    d.pt[0] = g.fields.list[b_idx].p;
    return false;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot == 1) if (c.buf(g, e)) |b| if (c.effect.blocksCast(b) and c.abilities.ready(h, 1)) {
        h.mp -= manaCost(h, 1);
        h.cd[1] = c.abilityOf(h, 1).cooldown(h.rank[1], c.st(g, e).?.*);
        h.cd_max[1] = h.cd[1];
        cleanseAndHeal(g, e, h);
        return true;
    };
    return false;
}
fn clearTrialDot(d: *c.kits.DynState) void {
    d.f[1] = 0;
    d.f[2] = 0;
    d.ent[0] = .none;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    ensureCharges(h);
    const d = c.dyn(h);
    c.tickDown(&d.f[0], c.dt);
    d.u[2] = if (d.f[0] <= 0) 1 else 0;
    c.tickDown(&d.f[3], c.dt);
    c.tickDown(&d.f[4], c.dt);
    const u = c.unit(g, e).?;
    if (d.f[5] > 0) {
        if (c.tickWindow(&d.f[5]) and d.u[3] > 0) {
            g.fields.clearSlot(g, e, 3);
            if (c.spawnZone(g, e, d.pt[1], K.r_rad, 8.0, .{ .slot = 3, .tick_interval = d.f[7], .dmg = d.f[8] })) |f| f.tick_acc = d.f[7] - c.dt;
            spawnBarrageWave(g, e, d.pt[1], d.u[3]);
            d.u[3] -= 1;
            d.f[6] = 0;
        }
    } else if (d.u[3] > 0) {
        const salvo_dt = d.f[7] * 0.5;
        d.f[6] += c.dt;
        while (d.f[6] >= salvo_dt and d.u[3] > 0) {
            d.f[6] -= salvo_dt;
            spawnBarrageWave(g, e, d.pt[1], d.u[3]);
            d.u[3] -= 1;
        }
    }
    if (d.f[1] > 0) {
        const tgt = d.ent[0];
        if (tgt.isNone() or g.aliveUnit(tgt) == null) clearTrialDot(d) else {
            g.hit(.{ .src = e, .dst = tgt, .amount = d.f[2] * c.dt, .dtype = .true_damage, .flags = .{ .proc = true } });
            if (c.tickWindow(&d.f[1])) clearTrialDot(d);
        }
    }
    if (d.u[4] == 1 and c.tickWindow(&d.f[9])) {
        d.u[4] = 0;
        if (g.fields.findNearestBarrel(e, d.pt[2], 95.0)) |b_idx| hitBarrel(g, e, h, b_idx, d.f[10], true);
    }
    if (d.u[1] == 1) {
        if (g.fields.findNearestBarrel(e, d.pt[0], 100.0)) |b_idx| {
            _ = trySwingBarrel(g, e, h, b_idx, true);
        } else d.u[1] = 0;
    }
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
        for (c.effect.queryCircle(g, e, u.team, f.p, f.radius, .{}).slice()) |dst| _ = c.applyCc(g, e, dst, .slow, 0.75, 0.30);
        if (d.perm_u >= 500) for (g.heroes[u.team]) |ally| if (g.aliveUnit(ally) != null and c.posOf(g, ally).dist(f.p) <= f.radius) c.addMs(g, ally, 0.40, 2.0, false);
    }
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind.structure()) return;
    const d = c.dyn(kh);
    if (!((d.f[3] > 0 and victim.eql(d.ent[1])) or d.f[4] > 0) or kh.rank[0] == 0) return;
    const q_idx = c.rankIdx(kh.rank[0], 5);
    g.giveGold(killer, 3.0 + @as(f32, @floatFromInt(q_idx)), c.posOf(g, victim));
    d.perm_u +|= 4 + @as(u16, @intCast(q_idx));
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e).?;
    const my_pos = c.posOf(ctx.g, ctx.e);
    const a = ctx.spell.def;
    const r = ctx.spell.rank;
    if (ctx.spell.origin_slot == 0) {
        var q_dmg: f32 = 10.0 + 30.0 * @as(f32, @floatFromInt(c.rankIdx(r, 5))) + ctx.stats.ad;
        const is_crit = ctx.stats.crit > 0 and ctx.g.prng.random().float(f32) < ctx.stats.crit;
        if (is_crit) q_dmg *= (1.75 + ctx.stats.crit_dmg);
        const tgt = c.nearestEnemy(ctx.g, ctx.e, ctx.cursor, 240.0);
        if (ctx.g.fields.findNearestBarrel(ctx.e, ctx.cursor, 180.0)) |b_idx| {
            const bp = ctx.g.fields.list[b_idx].p;
            if (bp.dist(my_pos) <= K.q_r + 65.0 and (tgt.isNone() or bp.dist(ctx.cursor) <= c.posOf(ctx.g, tgt).dist(ctx.cursor))) {
                var barrel_dmg = q_dmg;
                if (ctx.h.item.spellblade_t > 0 and (ctx.h.hasPassive(.trinity_force) or ctx.h.hasPassive(.sheen))) {
                    ctx.h.item.spellblade_t = 0;
                    ctx.h.item.spellblade_cd = 1.5;
                    barrel_dmg += (def.base.ad + def.per.ad * @as(f32, @floatFromInt(ctx.h.level -| 1))) * (if (ctx.h.hasPassive(.trinity_force)) @as(f32, 2.0) else 1.0);
                }
                const dist = @max(1.0, bp.dist(my_pos));
                _ = c.spawnLinear(ctx.g, ctx.e, bp, a, 0, .{ .start = my_pos, .dir = bp.sub(my_pos), .speed = K.q_spd, .range = dist, .width = 20, .dtype = .magic, .flags = .{}, .vfx_slot = 0, .size = 20, .blockable = false, .reflectable = false, .no_collide = true });
                d.pt[2] = bp;
                d.f[9] = dist / K.q_spd;
                d.f[10] = barrel_dmg;
                d.u[4] = 1;
                return;
            }
        }
        d.f[3] = 0.6;
        if (!tgt.isNone() and c.posOf(ctx.g, tgt).dist(my_pos) <= K.q_r + 80.0) {
            d.ent[1] = tgt;
            _ = c.spawnHoming(ctx.g, ctx.e, tgt, a, q_dmg, .{ .start = my_pos, .speed = K.q_spd, .dtype = .physical, .flags = .{ .basic = true, .ability = true, .crit = is_crit }, .hit_style = a.style, .size = 20 });
        } else {
            d.ent[1] = .none;
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, q_dmg, K.q_spd, K.q_r, 35, false);
        }
    } else if (ctx.spell.origin_slot == 1) {
        cleanseAndHeal(ctx.g, ctx.e, ctx.h);
    } else if (ctx.spell.origin_slot == 2) {
        ensureCharges(ctx.h);
        const place_p = ctx.g.nav.snap(my_pos.add(c.dirTo(my_pos, ctx.cursor).mul(@min(ctx.cursor.sub(my_pos).len(), K.e_r))));
        const hp_ticks: u8 = if (ctx.h.level >= 13) 1 else 3;
        const decay: f32 = if (ctx.h.level >= 13) 0.5 else if (ctx.h.level >= 7) 1.0 else 2.0;
        if (ctx.g.fields.spawnBarrel(ctx.e, u.team, place_p, K.e_rad, 25.0, ctx.stats.ad, hp_ticks)) |idx| {
            ctx.g.fields.list[idx].tick_interval = decay;
            ctx.g.fields.list[idx].slot = 2;
        }
    } else if (ctx.spell.origin_slot == 3) {
        const wave_dmg: f32 = 40.0 + 30.0 * @as(f32, @floatFromInt(c.rankIdx(r, 3))) + 0.10 * ctx.stats.ap;
        const wave_count: u8 = if (d.perm_u >= 500) 18 else 12;
        ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
        d.pt[1] = ctx.cursor;
        d.f[5] = 0.50;
        d.f[6] = 0;
        d.f[7] = 8.0 / @as(f32, @floatFromInt(wave_count));
        d.f[8] = wave_dmg;
        d.u[3] = wave_count * 2;
        ctx.g.fx(ctx.cursor, .{ .kind = .telegraph_ring, .dur = 0.50, .radius = K.r_rad, .team = u.team, .color = c.style.vfx_pal.flame });
        ctx.g.emit(.{ .area = .{ .p = ctx.cursor, .dir = 0, .radius = K.r_rad, .a = a, .src = ctx.e, .variant = 1 } });
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    const b = c.buf(ctx.g, ctx.e) orelse return false;
    if (ctx.slot == 1) return if (b.has(.stun) or b.has(.root) or b.has(.slow) or b.has(.silence) or my_hp.hp < my_hp.max * 0.65) ctx.cast(ctx.p) else false;
    if (ctx.slot == 2) return if (ctx.h.spell.charges[2].charges > 0 and ctx.dist <= K.e_r * 0.9 and ctx.g.fields.findNearestBarrel(ctx.e, ctx.tp, K.e_rad * 0.85) == null) ctx.cast(ctx.tp) else false;
    if (ctx.slot == 0) {
        if (ctx.g.fields.findNearestBarrel(ctx.e, ctx.tp, K.e_rad * 0.9)) |b_idx| if (ctx.g.fields.list[b_idx].p.dist(ctx.p) <= K.q_r) return ctx.cast(ctx.g.fields.list[b_idx].p);
        return c.aiTarget(ctx, K.q_r * 0.92);
    }
    return if (ctx.slot == 3 and ctx.ehp.hp < ctx.ehp.max * 0.75 and ctx.dist <= 2400) ctx.cast(ctx.tp) else false;
}

test "gangplank kit" {
    if (!@hasField(c.data.HeroKind, "gangplank")) return error.SkipZigTest;
    var r = try c.Rig.init(@field(c.data.HeroKind, "gangplank"));
    defer r.deinit();
    const start = r.myPos();
    const fp = start.add(.{ .x = 300, .y = 0 });
    r.g.teleport(r.foe, fp);
    const h = c.hero(r.g, r.me).?;
    r.cast(2, fp);
    r.run(0.35);
    const b_idx = r.g.fields.findNearestBarrel(r.me, fp, 100) orelse return error.TestUnexpectedResult;
    try c.std.testing.expect(r.g.fields.list[b_idx].slot == 2 and h.spell.charges[2].charges == 2);
    h.kit.dyn.f[0] = 10.0;
    var hp0 = r.foeHp(r.foe);
    r.cast(0, fp);
    r.run(0.45);
    try c.std.testing.expect(r.g.fields.findNearestBarrel(r.me, fp, 100) == null and r.foeHp(r.foe) < hp0 and h.kit.dyn.f[0] == 0);
    h.cd[0] = 0;
    h.cd[2] = 0;
    const k1 = start.add(.{ .x = 260, .y = 0 });
    const k2 = start.add(.{ .x = 660, .y = 0 });
    r.g.teleport(r.foe, k2.add(.{ .x = 120, .y = 0 }));
    r.cast(2, k1);
    r.run(0.35);
    r.cast(2, k2);
    r.run(0.35);
    hp0 = r.foeHp(r.foe);
    r.cast(0, k1);
    r.run(0.42);
    try c.std.testing.expect(r.g.fields.findNearestBarrel(r.me, k1, 100) == null and r.g.fields.findNearestBarrel(r.me, k2, 100) != null);
    r.run(0.35);
    try c.std.testing.expect(r.g.fields.findNearestBarrel(r.me, k2, 100) == null and r.foeHp(r.foe) < hp0);
    r.g.teleport(r.foe, fp);
    c.hp(r.g, r.me).?.hp = 400;
    _ = c.applyCc(r.g, r.foe, r.me, .slow, 3.0, 0.5);
    try c.std.testing.expect(r.hasBuff(r.me, .slow));
    r.cast(1, start);
    r.run(0.35);
    try c.std.testing.expect(!r.hasBuff(r.me, .slow) and r.myHp() > 400);
    const far = start.add(.{ .x = 2000, .y = 1100 });
    r.g.teleport(r.foe, far);
    hp0 = r.foeHp(r.foe);
    r.cast(3, far);
    r.run(0.35);
    var fq = r.g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == K.r_rad) break;
    } else return error.TestUnexpectedResult;
    r.run(1.2);
    for (r.g.fields.list) |fl| {
        if (fl.kind == .ground_zone and fl.owner.eql(r.me) and fl.slot == 3) break;
    } else return error.TestUnexpectedResult;
    try c.std.testing.expect(r.foeHp(r.foe) < hp0);
}
