const c = @import("common.zig");

const K = .{ .tag = @as(u8, 1), .ttl = @as(f32, 45.0), .blast_r = @as(f32, 250.0), .ms = @as(f32, 350.0) };

pub const def: c.data.HeroDef = .{
    .name = "安妮",
    .title = "黑暗之子",
    .role = "远程 · 爆发法师",
    .lore = "火苗跃动于小熊怀中，童声未落，烈焰已吞没战局。",
    .passive = .{ "嗜火", "每施放 4 次技能，下一次伤害技能将眩晕命中目标 1.25–1.75 秒" },
    .base = .{ .hp = 560, .mp = 418, .hp_regen = 1.1, .mp_regen = 1.6, .ad = 50, .armor = 23, .mr = 30, .attack_speed = 0.61, .ms = 335, .range = 625 },
    .per = .{ .hp = 99.33, .mp = 26.25, .hp_regen = 0.114, .mp_regen = 0.168, .ad = 2.75, .armor = 4.15, .mr = 1.35, .as_pct = 0.0136 },
    .projectile_speed = 1500,
    .abilities = .{
        .{ .name = "碎裂之火", .desc = "投掷跟踪火球造成魔法伤害；击杀目标返还全部法力与 50% 冷却", .kind = .special, .style = .bolt_magic, .cd = 4, .mana = 60, .dmg = 80, .dmg_per = 45, .ap = 0.80, .dtype = .magic, .range = 625, .speed = 1400, .windup = 0.25, .recover = 0.10 },
        .{ .name = "焚烧", .desc = "向锥形区域喷吐烈焰，对范围内敌人造成魔法伤害", .kind = .special, .style = .arc_slash, .cd = 8, .mana = 70, .dmg = 70, .dmg_per = 40, .ap = 0.80, .dtype = .magic, .range = 600, .radius = 24.76 * c.std.math.pi / 180.0, .windup = 0.25, .recover = 0.10 },
        .{ .name = "熔岩护盾", .desc = "为自身或友军及提伯斯提供护盾与衰减移速；受击时对攻击者反弹魔法伤害", .kind = .special, .style = .buff_shield, .cd = 10, .mana = 60, .ap = 0.40, .dtype = .magic, .range = 800, .shield = 60, .shield_per = 35, .buff_dur = 3.0, .windup = 0, .recover = 0 },
        .{ .name = "召唤：提伯斯", .desc = "被动提供法术穿透；主动爆裂召唤提伯斯，带灼烧光环且安妮眩晕敌人或阵亡时狂暴", .kind = .special, .style = .ult_burst, .cd = 130, .cd_per = 15, .mana = 100, .dmg = 150, .dmg_per = 125, .ap = 0.75, .dtype = .magic, .range = 600, .radius = K.blast_r, .windup = 0.25, .recover = 0 },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .rabadons, .liandrys, .zhonyas, .void_staff, .rylais },
};

fn stunDur(level: u8) f32 {
    return if (level >= 11) 1.75 else if (level >= 6) 1.50 else 1.25;
}
fn consumeOrStack(h: *c.comp.Hero) bool {
    if (h.kit.dyn.u[0] >= 4) {
        h.kit.dyn.u[0] = 0;
        return true;
    }
    h.kit.dyn.u[0] += 1;
    return false;
}
fn enrageTibbers(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const tib = c.summon.findOwned(g, e, K.tag) orelse return;
    h.kit.dyn.f[4] = 3.0;
    c.addBuff(g, tib, .{ .kind = .ms, .value = 1.0, .time = 3.0, .dur = 3.0, .src = e });
    if (c.st(g, tib)) |tst| {
        tst.as_pct = 1.75;
        tst.ms = K.ms * 2.0;
    }
}
fn pickNear(g: *c.Game, src: c.Entity, origin: c.Vec2, cursor: c.Vec2, range: f32, allies: bool) c.Entity {
    const u = c.unit(g, src) orelse return if (allies) src else .none;
    if (allies and cursor.dist(origin) <= 220.0) return src;
    var best: c.Entity = if (allies) src else .none;
    var best_d: f32 = if (allies) 250.0 else c.std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (allies) {
            if (!tu.alive or tu.team != u.team or (tu.kind != .hero and tu.kind != .summon) or r.e.eql(src)) continue;
        } else if (tu.kind.structure() or !g.aimable(r.e, u.team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (if (allies) p.dist(origin) > range + tu.radius else p.dist(origin) - tu.radius > range) continue;
        const cd = p.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best = r.e;
        }
    }
    return best;
}
fn grantMolten(g: *c.Game, src: c.Entity, dst: c.Entity, sh_val: f32, ms_val: f32) void {
    c.shieldUnit(g, dst, sh_val, 3.0);
    const b = c.buf(g, dst) orelse return;
    for (&b.list) |*bx| {
        if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) bx.src = src;
    }
    b.add(.{ .kind = .ms, .value = ms_val, .time = 1.0, .dur = 1.0, .src = src });
}
fn tryReflectThorns(g: *c.Game, e: c.Entity, h: *c.comp.Hero, attacker: c.Entity) void {
    const d = c.dyn(h);
    if (d.f[0] <= 0 or d.f[1] <= 0 or attacker.isNone() or attacker.eql(e)) return;
    const u = c.unit(g, e) orelse return;
    const au = c.unit(g, attacker) orelse return;
    if (!au.alive or au.team == u.team or au.kind.structure() or c.kits.realmIsolated(g, e, attacker)) return;
    if (c.hero(g, attacker)) |ah| {
        const bit: u8 = @as(u8, 1) << @intCast(ah.slot % 8);
        if (d.u[3] & bit != 0) return;
        d.u[3] |= bit;
    } else {
        if (d.ent[2].eql(attacker)) return;
        d.ent[2] = attacker;
    }
    g.hit(.{ .src = e, .dst = attacker, .amount = d.f[1], .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = c.abilityOf(h, 2).style });
}
fn qArrivedHit(g: *const c.Game, q_proj: c.Entity, dst: c.Entity) bool {
    if (q_proj.isNone()) return false;
    const qp = g.w.get(q_proj, .proj) orelse return false;
    const qpos = c.pos(g, q_proj) orelse return false;
    return qp.target.eql(dst) and qpos.p.dist(qpos.prev) < 0.01;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const base = c.abilityOf(h, slot).mana;
    return if (slot < 3) c.manaLinear(h.rank[slot], base, 5.0) else base;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.rank[3] > 0) s.magic_pen += 0.05 + 0.05 * @as(f32, @floatFromInt(h.rank[3]));
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (slot != 0) return true;
    const my_pos = c.posOf(g, e);
    const r = c.abilityOf(h, 0).range;
    return !(if (cursor) |cur| pickNear(g, e, my_pos, cur, r + 60.0, false) else c.nearestEnemy(g, e, my_pos, r)).isNone();
}
pub fn intercept(g: *c.Game, e: c.Entity, _: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot != 3) return false;
    if (c.buf(g, e)) |b| if (c.effect.blocksCast(b)) return false;
    const tib = c.summon.findOwned(g, e, K.tag) orelse return false;
    const u = c.unit(g, e) orelse return false;
    const order = c.ord(g, tib) orelse return false;
    const tgt = pickNear(g, e, cursor, cursor, 160.0, false);
    order.* = if (!tgt.isNone() and g.aimable(tgt, u.team)) .{ .kind = .attack, .target = tgt } else .{ .kind = .move, .point = g.nav.snap(cursor) };
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const u = c.unit(ctx.g, ctx.e) orelse return;
    const my_pos = c.posOf(ctx.g, ctx.e);
    const a = ctx.spell.def;
    switch (ctx.spell.origin_slot) {
        0 => {
            var target = pickNear(ctx.g, ctx.e, my_pos, ctx.cursor, a.range + 60.0, false);
            if (target.isNone()) target = c.nearestEnemy(ctx.g, ctx.e, my_pos, a.range);
            if (target.isNone()) return;
            d.ent[1] = c.spawnHoming(ctx.g, ctx.e, target, a, ctx.dmg, .{});
            d.u[1..3].* = .{ @intFromBool(consumeOrStack(ctx.h)), ctx.spell.rank };
        },
        1 => {
            const stun = consumeOrStack(ctx.h);
            if (c.coneBurst(ctx.g, ctx.e, my_pos, c.dirTo(my_pos, ctx.cursor).angle(), a.range, a.radius, a, ctx.dmg, .{ .cc = .{ .kind = if (stun) .stun else .none, .dur = if (stun) stunDur(ctx.h.level) else 0, .amt = 1.0 } }) > 0 and stun) enrageTibbers(ctx.g, ctx.e, ctx.h);
        },
        2 => {
            if (d.u[0] < 4) d.u[0] += 1;
            const tgt = pickNear(ctx.g, ctx.e, my_pos, ctx.cursor, a.range, true);
            const r_f: f32 = @floatFromInt(ctx.spell.rank -| 1);
            const sh_val = a.shield + a.shield_per * r_f + a.ap * ctx.stats.ap;
            const ms_val = c.effect.levelLerp(ctx.h.level, 0.20, 0.5353);
            grantMolten(ctx.g, ctx.e, tgt, sh_val, ms_val);
            ctx.g.emit(.{ .area = .{ .p = c.posOf(ctx.g, tgt), .dir = 0, .radius = 120, .a = a, .src = ctx.e } });
            if (c.summon.findOwned(ctx.g, ctx.e, K.tag)) |tib| if (!tgt.eql(tib)) grantMolten(ctx.g, ctx.e, tib, sh_val, ms_val);
            d.ent[2..4].* = .{ .none, tgt };
            d.f[0..3].* = .{ 3.0, 25.0 + 10.0 * r_f + 0.40 * ctx.stats.ap, ctx.g.time };
            d.u[3] = 0;
        },
        3 => {
            const stun = consumeOrStack(ctx.h);
            const cast_pos = ctx.g.nav.snap(my_pos.add(c.dirTo(my_pos, ctx.cursor).mul(@min(ctx.cursor.sub(my_pos).len(), a.range))));
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            c.summon.killOldest(ctx.g, ctx.e, K.tag, 0);
            const r_f: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 3));
            const tib = c.summon.spawn(ctx.g, .{ .owner = ctx.e, .team = u.team, .kind = .pet, .p = cast_pos, .hp = 1300.0 + 900.0 * r_f + 0.75 * ctx.stats.ap, .ad = 50.0 + 25.0 * r_f + 0.15 * ctx.stats.ap, .armor = 30.0 + 20.0 * r_f, .mr = 30.0 + 20.0 * r_f, .ms = K.ms, .range = 150, .attack_speed = 0.625, .radius = 55, .ttl = K.ttl, .leash = 2000, .tag = K.tag });
            d.ent[0] = tib;
            d.u[4] = ctx.spell.rank;
            d.f[3] = 0;
            if (ctx.g.fields.allocSlot()) |idx| ctx.g.fields.list[idx] = .{ .kind = .ground_zone, .owner = ctx.e, .target = tib, .team = u.team, .p = cast_pos, .radius = 350.0, .left = K.ttl, .dur = K.ttl, .follow_target = true, .slot = 3 };
            const hit_n = c.burstHit(ctx.g, ctx.e, cast_pos, K.blast_r, a, ctx.dmg, .{ .cc = .{ .kind = if (stun) .stun else .none, .dur = if (stun) stunDur(ctx.h.level) else 0, .amt = 1.0 } });
            if (stun and hit_n > 0) enrageTibbers(ctx.g, ctx.e, ctx.h);
        },
        else => {},
    }
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    if (h.kit.dyn.f[0] <= 0 or !h.kit.dyn.ent[3].eql(e)) return;
    if (c.hp(g, e)) |hp| tryReflectThorns(g, e, h, hp.last_src);
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (flags.proc or !flags.ability or tu.kind.structure() or h.kit.dyn.u[1] != 1 or !qArrivedHit(g, h.kit.dyn.ent[1], dst)) return;
    h.kit.dyn.u[1] = 0;
    if (c.applyCc(g, src, dst, .stun, stunDur(h.level), 1.0)) enrageTibbers(g, src, h);
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, _: c.data.UnitKind) void {
    if (!qArrivedHit(g, kh.kit.dyn.ent[1], victim)) return;
    const mana_refund = c.manaLinear(@max(@as(u8, 1), kh.kit.dyn.u[2]), 60.0, 5.0);
    kh.mp = @min(if (c.st(g, killer)) |st| st.mp else kh.mp + mana_refund, kh.mp + mana_refund);
    kh.cd[0] *= 0.5;
    kh.kit.dyn.ent[1] = .none;
    kh.kit.dyn.u[1] = 0;
}
pub fn onDeath(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    h.kit.dyn.u[0..2].* = .{ 0, 0 };
    enrageTibbers(g, e, h);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const q_proj = d.ent[1];
    if (!q_proj.isNone()) {
        const keep = if (g.w.get(q_proj, .proj)) |qp| (!qp.reflected and qp.src.eql(e) and if (c.pos(g, q_proj)) |qpos| qpos.p.dist(qpos.prev) >= 0.01 else false) else false;
        if (!keep) {
            d.ent[1] = .none;
            d.u[1] = 0;
        }
    }
    if (d.f[0] > 0) {
        const tgt = d.ent[3];
        if (!tgt.isNone() and !tgt.eql(e)) if (c.hp(g, tgt)) |thp| if (thp.last_hit >= g.time - c.dt * 0.5 and thp.last_hit > d.f[2]) {
            d.f[2] = thp.last_hit;
            tryReflectThorns(g, e, h, thp.last_src);
        };
        if (c.tickWindow(&d.f[0])) {
            d.ent[2..4].* = .{ .none, .none };
            d.u[3] = 0;
        }
    }
    if (c.summon.findOwned(g, e, K.tag)) |tib| {
        d.ent[0] = tib;
        c.tickDown(&d.f[4], c.dt);
        if (c.st(g, tib)) |tst| {
            var ms_bonus: f32 = 0;
            var slow: f32 = 0;
            if (c.buf(g, tib)) |tb| for (tb.list) |bx| switch (bx.kind) {
                .ms => ms_bonus = @max(ms_bonus, if (bx.dur > 0) bx.value * (bx.time / bx.dur) else bx.value),
                .slow => slow = @max(slow, bx.value),
                else => {},
            };
            tst.as_pct = if (d.f[4] > 0) 1.75 else 0.0;
            tst.ms = K.ms * (1.0 + ms_bonus) * (1.0 - slow);
        }
        d.f[3] += c.dt;
        if (d.f[3] >= 0.5) {
            d.f[3] -= 0.5;
            const u = c.unit(g, e) orelse return;
            const aura_dmg = c.manaLinear(@max(@as(u8, 1), d.u[4]), 10.0, 5.0) + 0.06 * c.st(g, e).?.ap;
            for (c.effect.queryCircle(g, e, u.team, c.posOf(g, tib), 350.0, .{}).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = aura_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = c.abilityOf(h, 3).style });
        }
    } else {
        d.ent[0] = .none;
        d.f[4] = 0;
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.slot == 3 and c.summon.findOwned(ctx.g, ctx.e, K.tag) != null) return false;
    if (ctx.slot == 2) {
        const my_hp = c.hp(ctx.g, ctx.e).?;
        return ctx.dist <= 650.0 and (ctx.h.kit.dyn.u[0] == 3 or my_hp.hp < my_hp.max * 0.9) and ctx.cast(ctx.p);
    }
    return ctx.dist <= ctx.a.range * 0.95 and (ctx.slot != 3 or ctx.ehp.hp <= ctx.ehp.max * 0.92 or ctx.h.kit.dyn.u[0] >= 4) and ctx.cast(ctx.tp);
}

fn rigAnnie() !c.Rig {
    var r = try c.Rig.init(.annie);
    r.maxFoe();
    r.foeAt(6700, 7000);
    return r;
}
fn castRun(r: *c.Rig, slot: u8, at: c.Vec2, sec: f32) void {
    r.cast(slot, at);
    r.run(sec);
}

test "annie pyromania stuns every 4th cast and Q refunds mana and half CD on kill" {
    var r = try rigAnnie();
    defer r.deinit();
    const t = c.std.testing;
    for ([_]struct { s: u8, self: bool, sec: f32 }{ .{ .s = 0, .self = false, .sec = 0.5 }, .{ .s = 1, .self = false, .sec = 0.4 }, .{ .s = 2, .self = true, .sec = 4.1 }, .{ .s = 0, .self = false, .sec = 0.6 } }) |st| castRun(&r, st.s, if (st.self) r.myPos() else r.foePos(), st.sec);
    const h = c.hero(r.g, r.me).?;
    try t.expect(h.kit.dyn.u[0] == 4 and !r.hasBuff(r.foe, .stun));
    r.foeAt(6700, 7000);
    r.run(5.0);
    castRun(&r, 1, r.foePos(), 0.45);
    try t.expect(r.hasBuff(r.foe, .stun) and h.kit.dyn.u[0] == 0);
    const creep = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6650, .y = 7000 }, .prev = .{ .x = 6650, .y = 7000 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 }, .health = c.comp.Health{ .hp = 20, .max = 400 }, .stats = c.data.Stats{ .hp = 400 }, .buffs = c.comp.Buffs{} });
    r.tick();
    h.mp = 500;
    castRun(&r, 0, c.posOf(r.g, creep), 0.6);
    try t.expect(r.g.aliveUnit(creep) == null and h.mp >= 495.0 and h.cd[0] < 2.2);
}
test "annie E shields, hastes, and reflects magic thorns once per attacker" {
    var r = try rigAnnie();
    defer r.deinit();
    const t = c.std.testing;
    const foe_hp0 = r.foeHp(r.foe);
    const base_ms = c.st(r.g, r.me).?.ms;
    r.cast(2, r.myPos());
    r.tick();
    var has_sh = false;
    for (c.buf(r.g, r.me).?.list) |bx| has_sh = has_sh or (bx.kind == .shield and bx.src.eql(r.me) and bx.time > 0);
    try t.expect(c.hp(r.g, r.me).?.shield > 100 and c.st(r.g, r.me).?.ms > base_ms * 1.3 and has_sh);
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 50, .dtype = .physical, .flags = .{ .basic = true } });
    r.tick();
    const hp1 = r.foeHp(r.foe);
    try t.expect(hp1 < foe_hp0 - 30);
    r.g.hit(.{ .src = r.foe, .dst = r.me, .amount = 50, .dtype = .physical, .flags = .{ .basic = true } });
    r.tick();
    try t.expect(r.foeHp(r.foe) >= hp1 - 1.0);
}
test "annie R summons Tibbers pet with burn aura and enrage on stun" {
    var r = try rigAnnie();
    defer r.deinit();
    const t = c.std.testing;
    const h = c.hero(r.g, r.me).?;
    h.kit.dyn.u[0] = 4;
    const hp0 = r.foeHp(r.foe);
    castRun(&r, 3, r.foePos(), 0.35);
    const tib = c.summon.findOwned(r.g, r.me, 1).?;
    var has_aura = false;
    for (r.g.fields.list) |fx| has_aura = has_aura or (fx.kind == .ground_zone and fx.owner.eql(r.me) and fx.slot == 3 and fx.target.eql(tib));
    const hp_after_blast = r.foeHp(r.foe);
    try t.expect(has_aura and r.hasBuff(r.foe, .stun) and h.kit.dyn.f[4] > 2.0 and c.st(r.g, tib).?.as_pct > 1.0 and hp0 - hp_after_blast > 200);
    r.run(1.5);
    try t.expect(r.foeHp(r.foe) < hp_after_blast - 20);
}
