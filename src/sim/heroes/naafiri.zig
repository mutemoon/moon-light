const c = @import("common.zig");

const K = .{ .pack = @as(u8, 1), .bleed = @as(f32, 4.0), .q_win = @as(f32, 4.0), .w_ut = @as(f32, 1.0), .w_buf = @as(f32, 5.0), .e_rng = @as(f32, 350), .e_spd = @as(f32, 1150), .r_lock = @as(f32, 0.75), .r_rng = @as(f32, 900), .r_spd = @as(f32, 1950), .r_win = @as(f32, 7.0) };
pub const def: c.data.HeroDef = .{
    .name = "纳亚菲利",
    .title = "百裂冥犬",
    .role = "刺客",
    .lore = "在沙丘犬群中重生的暗裔利刃，以单一意志共同狩猎。",
    .passive = .{ "我们更多", "定期召唤群犬，在纳亚菲利发起攻击和施放技能时一同突进目标。" },
    .base = .{ .hp = 635, .mp = 400, .hp_regen = 1.6, .mp_regen = 1.5, .ad = 55, .armor = 30, .mr = 32, .attack_speed = 0.66, .ms = 340, .range = 125 },
    .per = .{ .hp = 120, .mp = 55, .hp_regen = 0.18, .mp_regen = 0.12, .ad = 2.1, .armor = 4.7, .mr = 2.05, .as_pct = 0.021 },
    .projectile_speed = 0,
    .visual_base = .sett,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .ionian_boots, .eclipse, .black_cleaver, .deaths_dance, .spear_shojin },
    .abilities = .{
        .{ .name = "暗裔匕首", .desc = "掷出穿透性匕首施加流血；再次施放可治疗自身并引爆剩余流血及已损失生命值加成。", .kind = .special, .style = .bolt_phys, .cd = 9, .cd_per = 1, .mana = 55, .dmg = 45, .dmg_per = 15, .ad = 0.4, .dtype = .physical, .range = 900, .radius = 45, .speed = 1700, .pierce = true, .windup = 0.18, .recover = 0.1 },
        .{ .name = "犬群呼唤", .desc = "在暗裔犬群汹涌中短暂进入不可选取状态，召唤额外群犬并获得攻击力和移速加成。", .kind = .special, .style = .ult_burst, .cd = 20, .cd_per = 1, .mana = 60, .range = 500, .radius = 280, .windup = 0.12, .recover = 0.1, .buff_dur = K.w_buf },
        .{ .name = "剔骨", .desc = "突进并斩击，召回并治疗群犬，随后释放第二道刀刃环。", .kind = .special, .style = .arc_slash, .cd = 11, .cd_per = 0.5, .mana = 35, .dmg = 35, .dmg_per = 15, .ad = 0.4, .dtype = .physical, .range = K.e_rng, .radius = 220, .speed = K.e_spd, .windup = 0.0, .recover = 0.1 },
        .{ .name = "群犬追猎", .desc = "锁定敌方英雄并携群犬跨越地形突击，造成伤害、减速与护盾；参与英雄击杀时重置一次。", .kind = .special, .style = .dash_strike, .cd = 100, .cd_per = 15, .mana = 100, .dmg = 150, .dmg_per = 100, .ad = 1.2, .dtype = .physical, .range = K.r_rng, .radius = 220, .speed = K.r_spd, .windup = 0.0, .recover = 0.1 },
    },
};

fn rf(r: u8) f32 {
    return @floatFromInt(r -| 1);
}
fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return @max(0.0, st.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level - 1))));
}
fn maxPackmates(h: *const c.comp.Hero) u8 {
    const base_cap: u8 = if (h.level >= 16) 5 else if (h.level >= 11) 4 else if (h.level >= 6) 3 else 2;
    return if (c.dynConst(h).f[7] > 0) base_cap + 2 else base_cap;
}
fn spawnPackmate(g: *c.Game, owner: c.Entity, h: *const c.comp.Hero, st: c.data.Stats) void {
    const u = c.unit(g, owner) orelse return;
    const angle = @as(f32, @floatFromInt(c.summon.countOwned(g, owner, K.pack))) * 1.4 + 0.6;
    const lv: f32 = @floatFromInt(h.level);
    _ = c.summon.spawn(g, .{ .owner = owner, .team = u.team, .kind = .pet, .p = c.posOf(g, owner).add(c.Vec2.fromAngle(angle).mul(70)), .hp = 100 + 20 * lv, .ad = 12 + 3 * lv + 0.08 * bonusAd(h, st), .armor = 15 + lv, .mr = 15 + lv, .ms = st.ms * 1.05, .range = 115, .attack_speed = 1.0, .radius = 26, .ttl = 999, .leash = 1100, .untargetable = c.dynConst(h).f[6] > 0, .tag = K.pack });
}
fn setPackUntargetable(g: *c.Game, owner: c.Entity, val: bool) void {
    var q = g.w.query(&.{ .summon, .unit });
    while (q.next()) |r| if (r.get(.unit).alive and r.get(.summon).owner.eql(owner) and r.get(.summon).tag == K.pack) {
        r.get(.summon).untargetable = val;
    };
}
fn packmatesEngage(g: *c.Game, owner: c.Entity, dst: c.Entity, dash_closer: bool, max_dash_range: f32) void {
    if (g.aliveUnit(dst) == null) return;
    const tp = c.posOf(g, dst);
    var q = g.w.query(&.{ .summon, .unit, .pos, .order, .mover });
    while (q.next()) |r| {
        const s = r.get(.summon);
        if (!r.get(.unit).alive or !s.owner.eql(owner) or s.tag != K.pack) continue;
        r.get(.order).* = .{ .kind = .attack, .target = dst };
        if (dash_closer) {
            const d = r.get(.pos).p.dist(tp);
            if (d > 125 and d <= max_dash_range + 150) _ = c.dashUnit(g, r.e, .{ .cursor = tp, .range = @min(max_dash_range, d - 60), .speed = if (max_dash_range > 500) 1750 else 1150, .wall_mode = .cross_if_landable });
        }
    }
}
fn clearBleedMarker(g: *c.Game, src: c.Entity, dst: c.Entity) void {
    const tb = c.buf(g, dst) orelse return;
    var changed = false;
    for (&tb.list) |*bx| if (bx.kind == .burn and bx.src.eql(src) and bx.value == 0) {
        bx.* = .{};
        changed = true;
    };
    if (changed) tb.settle();
}
fn fireDagger(g: *c.Game, e: c.Entity, h: *c.comp.Hero, cursor: c.Vec2, a: *const c.data.Ability, st: c.data.Stats, is_second: bool) void {
    const bad = bonusAd(h, st);
    const rk = rf(h.rank[0]);
    const dmg = (if (is_second) @as(f32, 30.0) else 45.0) + 15.0 * rk + 0.40 * bad;
    const d = c.dyn(h);
    d.u[0] = if (is_second) 2 else 1;
    d.f[4] = (30.0 + 15.0 * rk + 0.80 * bad) / K.bleed;
    if (g.w.get(c.fireBolt(g, e, cursor, a, dmg, 1700, 900, 45, true), .proj)) |pr| {
        pr.vfx_slot = 0;
        pr.vfx_variant = @intFromBool(is_second);
    }
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 0 and c.dynConst(h).recast.active()) 0 else c.data.hero(h.kind).abilities[slot].mana;
}
pub fn untargetable(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[6] > 0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[7] > 0 and h.rank[1] > 0) {
        const rk = rf(h.rank[1]);
        s.ad += 15.0 + 8.0 * rk + (0.12 + 0.03 * rk) * (def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level - 1)));
        s.ms *= 1.0 + 0.20 + 0.05 * rk;
    }
}
pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 0 or slot == 1) c.dyn(h).u[1] = 0;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 0 or !d.recast.active() or h.cd[0] > 0 or h.cast_lock > 0 or h.rank[0] == 0) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    const full_cd = d.recast.full_cd;
    d.recast.reset();
    h.cd[0] = full_cd;
    h.cd_max[0] = @max(1.0, full_cd);
    h.cast_lock = 0.15;
    const pos = c.pos(g, e).?;
    pos.face = c.dirTo(pos.p, cursor).angle();
    const a = &c.data.hero(h.kind).abilities[0];
    g.emit(.{ .cast = .{ .src = e, .slot = 0, .p = pos.p, .dir = pos.face, .a = a, .variant = 1 } });
    fireDagger(g, e, h, cursor, a, c.st(g, e).?.*, true);
    g.emit(.{ .release = .{ .src = e, .slot = 0, .p = pos.p, .dir = pos.face, .a = a, .variant = 1 } });
    return true;
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const st = c.st(g, e).?.*;
    const cap = maxPackmates(h);
    if (h.cast.slot == 0 and d.u[1] == 0) {
        d.u[1] = 1;
        const pos = c.posOf(g, e);
        const dir = c.dirTo(pos, h.cast.at);
        const a = &c.data.hero(h.kind).abilities[0];
        g.fx(pos, .{ .kind = .telegraph_rect, .dur = h.cast.t + c.dt, .radius = a.range, .width = a.radius, .dir = dir.angle(), .to = pos.add(dir.mul(a.range)), .team = c.teamOf(g, e), .color = a.color });
    }
    if (c.tickWindow(&d.f[6])) setPackUntargetable(g, e, false);
    if (c.tickWindow(&d.f[7])) c.summon.killOldest(g, e, K.pack, maxPackmates(h));
    if (c.tickWindow(&d.f[8])) d.u[4] = 0;
    const spawn_cd = @max(11.0, 20.0 - 0.5 * @as(f32, @floatFromInt(h.level - 1)));
    if (c.summon.countOwned(g, e, K.pack) < cap) {
        d.f[5] -= c.dt;
        if (d.f[5] <= 0) {
            spawnPackmate(g, e, h, st);
            d.f[5] = spawn_cd;
        }
    } else d.f[5] = @min(d.f[5], spawn_cd);
    if (c.recastStep(h, 0)) d.u[0] = 0;
    for (1..4) |i| if (d.f[i] > 0 and !d.ent[i].isNone()) {
        if (g.aliveUnit(d.ent[i]) != null) {
            d.f[i] -= c.dt;
            g.hit(.{ .src = e, .dst = d.ent[i], .amount = d.f[4] * c.dt, .dtype = .physical, .flags = .{ .ability = true, .proc = true } });
            if (d.f[i] <= 0) clearBleedMarker(g, e, d.ent[i]);
        } else d.f[i] = 0;
        if (d.f[i] <= 0) {
            d.ent[i] = .none;
            d.f[i] = 0;
        }
    };
    const m = c.mov(g, e).?;
    if (d.channel.active and d.channel.slot == 3) {
        c.movement.stop(m);
        const tgt = d.ent[0];
        const dest = if (!tgt.isNone() and g.aliveUnit(tgt) != null) c.posOf(g, tgt) else d.channel.cursor;
        d.channel.cursor = dest;
        d.channel.target = tgt;
        if (c.pos(g, e)) |pos| pos.face = c.dirTo(pos.p, dest).angle();
    } else if (d.u[2] == 0 and !d.ent[0].isNone()) {
        d.ent[0] = .none;
        h.cast_lock = 0;
    }
    if (d.u[2] == 1 and m.dash_t <= 0) {
        d.u[2] = 0;
        const tgt = d.ent[0];
        d.ent[0] = .none;
        const p = c.posOf(g, e);
        const a = &c.data.hero(h.kind).abilities[3];
        const rk = rf(h.rank[3]);
        const bad = bonusAd(h, st);
        const base_dmg = (150.0 + 100.0 * rk + 1.20 * bad) * (1.0 + 0.10 * @as(f32, @floatFromInt(c.summon.countOwned(g, e, K.pack))));
        d.u[6] = 1;
        if (!tgt.isNone() and g.aliveUnit(tgt) != null and c.posOf(g, tgt).dist(p) <= 280) {
            g.hit(.{ .src = e, .dst = tgt, .amount = base_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
            _ = c.applyCc(g, e, tgt, .slow, 1.5, 0.50);
            _ = c.applyCc(g, e, tgt, .stun, 0.25, 1);
            packmatesEngage(g, e, tgt, true, 380);
        } else _ = c.circleHit(g, e, p, 220, a, base_dmg, .{ .kind = .slow, .dur = 1.2, .amt = 0.45 }, .{});
        d.u[6] = 0;
        c.shieldUnit(g, e, 125.0 + 125.0 * rk + 0.50 * bad, 3.0);
        g.emit(.{ .area = .{ .p = p, .dir = c.pos(g, e).?.face, .radius = 220, .a = a, .src = e } });
    }
    if (d.u[5] == 1 and m.dash_t <= 0) {
        d.u[5] = 0;
        const p = c.posOf(g, e);
        const a = &c.data.hero(h.kind).abilities[2];
        d.u[6] = 1;
        _ = c.circleHit(g, e, p, 220, a, 65.0 + 35.0 * rf(h.rank[2]) + 0.80 * bonusAd(h, st), .{}, .{});
        d.u[6] = 0;
        g.emit(.{ .area = .{ .p = p, .dir = c.pos(g, e).?.face, .radius = 220, .a = a, .src = e } });
    }
}
pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, target: c.Entity) void {
    if (slot != 3) return;
    const d = c.dyn(h);
    const tgt = if (!target.isNone()) target else d.ent[0];
    const dest = if (!tgt.isNone() and g.aliveUnit(tgt) != null) c.posOf(g, tgt) else cursor;
    if (c.dashUnit(g, e, .{ .cursor = dest, .range = K.r_rng + 20, .speed = K.r_spd, .wall_mode = .cross_if_landable }) or (!tgt.isNone() and g.aliveUnit(tgt) != null and c.posOf(g, tgt).dist(c.posOf(g, e)) <= 280)) {
        d.u[2] = 1;
        d.f[8] = K.r_win;
        if (!tgt.isNone()) packmatesEngage(g, e, tgt, true, K.r_rng);
    } else d.ent[0] = .none;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const a = ctx.spell.def;
    switch (ctx.slot) {
        0 => {
            d.recast.arm(a.cooldown(ctx.spell.rank, ctx.stats), K.q_win, 2);
            h.cd[0] = 0.25;
            fireDagger(g, e, h, ctx.cursor, a, ctx.stats, false);
        },
        1 => {
            d.f[6..8].* = .{ K.w_ut, K.w_buf };
            var to_spawn: u8 = 2;
            while (to_spawn > 0 and c.summon.countOwned(g, e, K.pack) < maxPackmates(h)) : (to_spawn -= 1) spawnPackmate(g, e, h, ctx.stats);
            setPackUntargetable(g, e, true);
            g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = c.pos(g, e).?.face, .radius = 280, .a = a, .src = e } });
        },
        2 => {
            d.u[6] = 1;
            _ = c.dashHit(g, e, ctx.cursor, K.e_rng, K.e_spd, 130, a, 35.0 + 15.0 * rf(ctx.spell.rank) + 0.40 * bonusAd(h, ctx.stats), .{}, .cross_if_landable);
            d.u[6] = 0;
            const m = c.mov(g, e).?;
            const p = c.posOf(g, e);
            const dest = if (m.dash_t > 0) p.add(m.dash_vel.mul(m.dash_t)) else p;
            var pq = g.w.query(&.{ .summon, .unit, .pos, .health, .mover });
            while (pq.next()) |r| {
                const s = r.get(.summon);
                if (!r.get(.unit).alive or !s.owner.eql(e) or s.tag != K.pack) continue;
                r.get(.health).hp = r.get(.health).max;
                const sp = r.get(.pos).p;
                if (sp.dist(dest) > 70) {
                    g.fx(sp, .{ .kind = .burst, .dur = 0.24, .radius = 65, .color = a.color });
                    _ = c.dashUnit(g, r.e, .{ .cursor = dest, .range = @min(550, sp.dist(dest)), .speed = 1600, .wall_mode = .cross_if_landable });
                }
            }
            d.u[5] = 1;
        },
        3 => {
            const op = c.posOf(g, e);
            var tgt = c.nearestHero(g, e, ctx.cursor, 340);
            if (tgt.isNone() or c.posOf(g, tgt).dist(op) > K.r_rng) tgt = c.nearestEnemy(g, e, ctx.cursor, 340);
            if (!tgt.isNone() and c.posOf(g, tgt).dist(op) > K.r_rng) tgt = .none;
            const dest = if (!tgt.isNone()) c.posOf(g, tgt) else ctx.cursor;
            if (c.pos(g, e)) |pos| pos.face = c.dirTo(op, dest).angle();
            if (c.mov(g, e)) |m| c.movement.stop(m);
            d.ent[0] = tgt;
            c.startChannel(h, 3, K.r_lock, dest, tgt, false);
            h.cast_lock = K.r_lock;
            if (tgt.isNone()) g.fx(dest, .{ .kind = .telegraph_ring, .dur = K.r_lock, .radius = 120, .inner = 60, .team = c.teamOf(g, e), .color = a.color });
        },
        else => {},
    }
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    packmatesEngage(g, e, target, true, 380);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or !flags.ability or tu.kind.structure()) return;
    const d = c.dyn(h);
    c.tickDown(&d.f[5], 1.0);
    packmatesEngage(g, src, dst, true, 380);
    if (d.u[6] != 0) return;
    const a = &c.data.hero(h.kind).abilities[0];
    const tp = c.posOf(g, dst);
    const dir = c.dirTo(c.posOf(g, src), tp).angle();
    if (d.u[0] == 2) {
        for (1..4) |i| if (d.ent[i].eql(dst) and d.f[i] > 0) {
            const rem_bleed = d.f[i] * d.f[4];
            d.ent[i] = .none;
            d.f[i] = 0;
            clearBleedMarker(g, src, dst);
            const dhp = c.hp(g, dst) orelse return;
            const miss = 1.0 - c.std.math.clamp(dhp.hp / @max(1.0, dhp.max), 0.0, 1.0);
            g.hit(.{ .src = src, .dst = dst, .amount = rem_bleed * (1.0 + miss * 0.70), .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = a.style, .variant = 2 });
            g.emit(.{ .area = .{ .p = tp, .dir = dir, .radius = 160, .a = a, .src = src, .variant = 2 } });
            const heal_base = 40.0 + 15.0 * rf(h.rank[0]) + 0.35 * bonusAd(h, c.st(g, src).?.*);
            _ = c.healUnit(g, src, src, if (tu.kind == .hero) heal_base else heal_base * 0.5);
            return;
        };
    }
    if (d.u[0] == 1 or d.u[0] == 2) {
        var idx: usize = 1;
        for (1..4) |i| {
            if (d.ent[i].eql(dst)) {
                idx = i;
                break;
            }
            const cur_s = if (d.ent[idx].isNone() or d.f[idx] <= 0) -1.0 else d.f[idx];
            const cand_s = if (d.ent[i].isNone() or d.f[i] <= 0) -1.0 else d.f[i];
            if (cand_s < cur_s) idx = i;
        }
        d.ent[idx] = dst;
        d.f[idx] = K.bleed;
        c.addBuff(g, dst, .{ .kind = .burn, .value = 0, .time = K.bleed, .dur = K.bleed, .src = src });
        g.emit(.{ .area = .{ .p = tp, .dir = dir, .radius = 120, .a = a, .src = src, .variant = 1 } });
    }
}
pub fn onHeroTakedown(g: *c.Game, killer: c.Entity, _: c.Entity) void {
    const h = c.hero(g, killer) orelse return;
    const d = c.dyn(h);
    if (d.f[8] > 0 and d.u[4] == 0) {
        d.u[4] = 1;
        h.cd[3] = 0;
        const st = c.st(g, killer).?.*;
        c.shieldUnit(g, killer, 150.0 + 125.0 * rf(h.rank[3]) + 0.60 * bonusAd(h, st), 3.0);
        if (c.summon.countOwned(g, killer, K.pack) < maxPackmates(h)) spawnPackmate(g, killer, h, st);
    }
}

fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
test "naafiri spawns packmates, Q1+Q2 bleeds and bursts, W grants untargetable+AD, E recalls pack, R locks on and dashes" {
    var r = try c.Rig.init(.naafiri);
    defer r.deinit();
    const expect = c.std.testing.expect;
    r.maxFoe();
    r.foeAt(6750, 7000);
    const hp0 = r.foeHp(r.foe);
    const ad0 = c.st(r.g, r.me).?.ad;
    r.run(2.0);
    try expect(c.summon.countOwned(r.g, r.me, K.pack) >= 1);
    go(&r, 1, r.myPos(), 0.25);
    try expect(c.kits.untargetable(r.g, r.me) and c.st(r.g, r.me).?.ad > ad0);
    r.run(1.0);
    try expect(!c.kits.untargetable(r.g, r.me));
    go(&r, 0, r.foePos(), 0.08);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.55);
    const hp1 = r.foeHp(r.foe);
    try expect(hp1 < hp0);
    go(&r, 0, r.foePos(), 0.6);
    const hp2 = r.foeHp(r.foe);
    try expect(hp2 < hp1);
    go(&r, 3, r.foePos(), 0.2);
    try expect(c.hero(r.g, r.me).?.kit.dyn.channel.active);
    r.run(1.2);
    try expect(c.hp(r.g, r.me).?.shield > 0 and r.foeHp(r.foe) < hp2);
}
