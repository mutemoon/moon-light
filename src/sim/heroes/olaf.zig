const c = @import("common.zig");

pub const def: c.data.HeroDef = .{
    .name = "奥拉夫",
    .title = "狂战士",
    .role = "近战 · 战士 / 坦克",
    .lore = "来自弗雷尔卓德的狂怒战士，越是濒临死境便越加势不可挡。",
    .passive = .{ "狂战之怒", "随已损失生命值提升至多 50%–107.84% 攻速与 8%–27.67% 生命偷取（损失 70% 生命值达上限）" },
    .base = .{ .hp = 645, .mp = 316, .hp_regen = 1.3, .mp_regen = 1.5, .ad = 68, .armor = 35, .mr = 32, .attack_speed = 0.694, .ms = 350, .range = 150 },
    .per = .{ .hp = 119, .mp = 50, .hp_regen = 0.16, .mp_regen = 0.12, .ad = 4.7, .armor = 4.2, .mr = 2.05, .as_pct = 0.027 },
    .projectile_speed = 0,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .stridebreaker, .steelcaps, .sundered_sky, .steraks_gage, .deaths_dance, .spirit_visage },
    .abilities = .{
        .{ .style = .bolt_phys, .windup = 0.25, .recover = 0.10, .name = "逆流", .desc = "投掷战斧造成物理伤害并减速 30%–50%（1–3 秒），削减英雄 20% 护甲 4 秒；拾取战斧将冷却缩减至 2–0 秒", .kind = .special, .cd = 9, .mana = 50, .dmg = 70, .dmg_per = 50, .dtype = .physical, .range = 1000, .radius = 90, .speed = 1600 },
        .{ .style = .buff_shield, .windup = 0, .recover = 0, .name = "残暴打击", .desc = "重置普攻并获得 40%–80% 攻速持续 5 秒，同时获得持续 2 秒的护盾", .kind = .special, .cd = 16, .cd_per = 1, .mana = 50 },
        .{ .style = .cleave, .windup = 0.20, .recover = 0.05, .name = "鲁莽挥击", .desc = "消耗生命值对目标造成真实伤害，击杀目标时返还生命消耗；普攻减少冷却 1 秒（野怪 2 秒）", .kind = .special, .cd = 11, .cd_per = 1, .mana = 0, .dmg = 70, .dmg_per = 45, .ad = 0.50, .dtype = .true_damage, .range = 325 },
        .{ .style = .ult_burst, .windup = 0, .recover = 0, .name = "诸神黄昏", .desc = "被动获 10/15/20 双抗；主动净化并免疫控制 3 秒，获额外攻击力与面朝敌方英雄移速，普攻或 E 命中英雄可延长至多 2 秒", .kind = .special, .cd = 100, .cd_per = 10, .mana = 100, .range = 2000 },
    },
};

fn updateMissingHp(g: *const c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const hp = c.hp(g, e) orelse return;
    c.dyn(h).f[0] = if (hp.max > 0) @max(0.0, (hp.max - hp.hp) / hp.max) else 0.0;
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot == 0) c.manaLinear(h.rank[0], 50.0, 5.0) else if (slot < 4) def.abilities[slot].mana else 0.0;
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    const ratio = c.std.math.clamp(d.f[0] / 0.70, 0.0, 1.0);
    s.as_pct += c.effect.levelLerp(h.level, 0.50, 1.0784) * ratio;
    s.lifesteal += c.effect.levelLerp(h.level, 0.08, 0.2767) * ratio;
    if (h.rank[3] > 0) {
        const r_idx = c.rankIdx(h.rank[3], 3);
        const resist = ([3]f32{ 10, 15, 20 })[r_idx];
        s.armor += resist;
        s.mr += resist;
        if (d.f[6] > 0) {
            s.ad += ([3]f32{ 10, 20, 30 })[r_idx] + s.ad * 0.25;
            if (d.u[2] == 1) s.ms *= (1.0 + ([3]f32{ 0.20, 0.45, 0.70 })[r_idx]);
        }
    }
}
pub fn onHurt(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: f32, _: f32, _: c.data.DamageType) void {
    updateMissingHp(g, e, h);
}
pub fn onIncomingCc(_: *const c.Game, _: c.Entity, h: *c.comp.Hero, _: c.data.Cc) bool {
    return c.dynConst(h).f[6] > 0;
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    return slot != 2 or !c.nearestEnemy(g, e, c.posOf(g, e), 325.0).isNone();
}
fn activateR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.f[6..9].* = .{ 3.0, 0.0, 1.0 };
    d.u[2] = 0;
    if (c.buf(g, e)) |b| {
        for ([_]c.comp.BuffKind{ .slow, .root, .grounded, .silence, .disarm, .blind, .stun, .knockup, .fear, .charm, .taunt, .suppress, .polymorph }) |k| b.remove(k);
        b.add(.{ .kind = .unstoppable, .value = 1.0, .time = 3.0 });
    }
    if (c.unit(g, e)) |u| u.radius = 71.5;
}
fn extendR(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[6] <= 0 or d.f[7] >= 2.0) return;
    const add = @min(1.0, 2.0 - d.f[7]);
    d.f[6] += add;
    d.f[7] += add;
    c.addBuff(g, e, .{ .kind = .unstoppable, .value = 1.0, .time = d.f[6] });
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot != 3 or !c.abilities.ready(h, 3)) return false;
    const b = c.buf(g, e) orelse return false;
    if (b.has(.stasis) or !c.effect.blocksCast(b)) return false;
    const sp = c.spellbook.resolveSlot(h, 3);
    h.mp -= manaCost(h, 3);
    h.cd[3] = sp.def.cooldown(sp.rank, c.statsOf(g, e));
    h.cd_max[3] = h.cd[3];
    h.recall = 0;
    activateR(g, e, h);
    g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = c.posOf(g, e), .dir = if (c.pos(g, e)) |pc| pc.face else 0, .a = sp.def } });
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const land_p = ctx.g.nav.snap(pos.add(dir.mul(c.std.math.clamp(ctx.cursor.sub(pos).len(), 200.0, 1000.0))));
            const actual_dist = @max(1.0, land_p.dist(pos));
            d.pt[0..2].* = .{ land_p, pos };
            d.f[1..4].* = .{ actual_dist / 1600.0, @max(1.0, ctx.h.cd_max[0]), 0.0 };
            d.u[0..2].* = .{ 1, ctx.spell.rank };
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 0);
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, ctx.dmg + @max(0.0, ctx.stats.ad - (def.base.ad + def.per.ad * @as(f32, @floatFromInt(ctx.h.level -| 1)))), .{ .start = pos.add(dir.mul(c.radiusOf(ctx.g, ctx.e) * 0.5)), .dir = dir, .speed = 1600.0, .range = actual_dist, .width = 90.0, .dtype = .physical, .pierce = true, .vfx_slot = 0 });
        },
        1 => {
            const r_f: f32 = @floatFromInt(c.rankIdx(ctx.spell.rank, 5));
            d.f[9] = 5.0;
            c.addBuff(ctx.g, ctx.e, .{ .kind = .stats, .stats = .{ .as_pct = 0.40 + 0.10 * r_f }, .time = 5.0 });
            if (c.hp(ctx.g, ctx.e)) |hp| c.shieldUnit(ctx.g, ctx.e, (10.0 + 30.0 * r_f) + 0.17 * @min(@max(0.0, hp.max - hp.hp), hp.max * 0.70), 2.0);
            if (c.atk(ctx.g, ctx.e)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        2 => {
            const my_team = c.teamOf(ctx.g, ctx.e);
            var target: c.Entity = .none;
            var best_score: f32 = c.std.math.floatMax(f32);
            var q = ctx.g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                const p = r.get(.pos).p;
                if (u.kind.structure() or !ctx.g.targetable(r.e, my_team) or c.kits.realmIsolated(ctx.g, ctx.e, r.e) or p.dist(pos) - u.radius > 325.0) continue;
                const d_cur = p.dist(ctx.cursor);
                if (d_cur < best_score) {
                    best_score = d_cur;
                    target = r.e;
                }
            }
            if (target.isNone()) return;
            const tp = c.posOf(ctx.g, target);
            const dir = c.dirTo(pos, tp).angle();
            if (c.pos(ctx.g, ctx.e)) |pc| pc.face = dir;
            const hp_cost = 28.0 + 18.0 * @as(f32, @floatFromInt(c.rankIdx(ctx.spell.rank, 5))) + 0.20 * ctx.stats.ad;
            if (c.hp(ctx.g, ctx.e)) |hp| {
                hp.hp = @max(1.0, hp.hp - hp_cost);
                updateMissingHp(ctx.g, ctx.e, ctx.h);
            }
            d.ent[0] = target;
            d.f[4..6].* = .{ hp_cost, c.dt * 1.5 };
            ctx.g.hit(.{ .src = ctx.e, .dst = target, .amount = ctx.dmg, .dtype = .true_damage, .flags = .{ .ability = true, .proc = true }, .style = ctx.spell.def.style });
            ctx.g.fx(tp, .{ .kind = .sky_bolt, .dur = 0.26, .radius = 105.0, .color = c.style.vfx_pal.magenta });
            ctx.g.emit(.{ .area = .{ .p = tp, .dir = dir, .radius = 150.0, .a = ctx.spell.def, .src = ctx.e } });
            if (c.unit(ctx.g, target)) |tu| if (tu.kind == .hero) extendR(ctx.g, ctx.e, ctx.h);
        },
        3 => activateR(ctx.g, ctx.e, ctx.h),
        else => {},
    }
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dynConst(h);
    if (!flags.ability or flags.proc or d.u[0] != 1) return;
    const r_idx = c.rankIdx(if (d.u[1] > 0) d.u[1] else @max(1, h.rank[0]), 5);
    if (tu.kind.wild()) g.hit(.{ .src = src, .dst = dst, .amount = 20.0 + 15.0 * @as(f32, @floatFromInt(r_idx)), .dtype = .physical, .flags = .{ .ability = true, .proc = true } });
    _ = c.applyCc(g, src, dst, .slow, 1.0 + 2.0 * c.std.math.clamp(c.posOf(g, dst).dist(d.pt[1]) / 1000.0, 0.0, 1.0), 0.30 + 0.05 * @as(f32, @floatFromInt(r_idx)));
    if (tu.kind == .hero) if (c.buf(g, dst)) |db| {
        for (&db.list) |*x| if (x.kind == .stats and x.src.eql(src) and x.stats.armor < 0) {
            x.time = 4.0;
            return;
        };
        if (c.st(g, dst)) |dst_st| db.add(.{ .kind = .stats, .stats = .{ .armor = -dst_st.armor * 0.20 }, .time = 4.0, .src = src });
    };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    const tu = c.unit(g, target) orelse return;
    c.tickDown(&h.cd[2], if (tu.kind.wild()) 2.0 else 1.0);
    if (tu.kind == .hero) extendR(g, e, h);
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, _: c.data.UnitKind) void {
    const d = c.dyn(kh);
    if (d.f[5] > 0 and victim.eql(d.ent[0])) {
        _ = c.healUnit(g, killer, killer, d.f[4]);
        d.ent[0] = .none;
        d.f[5] = 0.0;
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    updateMissingHp(g, e, h);
    const d = c.dyn(h);
    if (c.tickWindow(&d.f[5])) d.ent[0] = .none;
    c.tickDown(&d.f[9], c.dt);
    if (d.u[0] == 1) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) {
            d.u[0] = 2;
            d.f[3] = 0.0;
            const dir_ang = c.dirTo(d.pt[1], d.pt[0]).angle();
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = dir_ang, .radius = 90.0, .a = &def.abilities[0], .src = e } });
            if (c.spawnZone(g, e, d.pt[0], 60.0, @max(0.5, d.f[2]), .{ .dtype = .physical, .slot = 0 })) |zf| zf.dir = dir_ang;
        }
    } else if (d.u[0] == 2) {
        d.f[2] -= c.dt;
        d.f[3] += c.dt;
        if (d.f[2] <= 0 or c.posOf(g, e).dist(d.pt[0]) <= 150.0) {
            if (d.f[2] > 0) h.cd[0] = @min(h.cd[0], @max(0.0, 2.0 - d.f[3]));
            d.u[0] = 0;
            g.fields.clearSlot(g, e, 0);
        }
    }
    if (d.f[6] > 0) {
        c.tickDown(&d.f[6], c.dt);
        if (d.f[8] > 0) {
            c.tickDown(&d.f[8], c.dt);
            const my_pos = c.pos(g, e) orelse return;
            const my_team = c.teamOf(g, e);
            const face_dir = c.Vec2.fromAngle(my_pos.face);
            d.u[2] = 0;
            for (g.heroes[1 - my_team]) |fe| {
                if (!g.aimable(fe, my_team) or c.kits.realmIsolated(g, e, fe)) continue;
                const fp = c.posOf(g, fe);
                const dist = fp.dist(my_pos.p);
                if (dist <= 2000.0 and (dist < 50.0 or face_dir.dot(c.dirTo(my_pos.p, fp)) > 0.0)) {
                    d.u[2] = 1;
                    break;
                }
            }
        } else d.u[2] = 0;
        if (d.f[6] <= 0) {
            d.u[2] = 0;
            if (c.unit(g, e)) |u| u.radius = 65.0;
        }
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        0 => c.aiLead(ctx, 950.0, 0.20),
        1 => if (my_hp.hp < my_hp.max * 0.92 or ctx.ehp.hp < ctx.ehp.max * 0.85) c.aiSelf(ctx, ctx.st.range + 180.0) else false,
        2 => c.aiTarget(ctx, 325.0),
        3 => if (my_hp.hp < my_hp.max * 0.75 or ctx.ehp.hp < ctx.ehp.max * 0.70 or (c.dynConst(ctx.h).f[6] <= 0 and (if (c.buf(ctx.g, ctx.e)) |b| c.effect.blocksMove(b) else false))) c.aiSelf(ctx, 650.0) else false,
        else => false,
    };
}

const expect = c.std.testing.expect;
fn go(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) void {
    r.cast(s, at);
    r.run(sec);
}
fn hasQZone(r: *const c.Rig) bool {
    for (r.g.fields.list) |fld| if (fld.kind == .ground_zone and fld.slot == 0 and fld.left > 0) return true;
    return false;
}
fn attackRun(r: *c.Rig, dur: f32) void {
    r.attack(r.foe);
    r.run(dur);
    r.stop();
}
fn prep(r: *c.Rig, fx: f32, heal_foe: bool) void {
    r.foeAt(fx, 7000);
    if (heal_foe) c.hp(r.g, r.foe).?.hp = c.hp(r.g, r.foe).?.max;
    r.run(0.05);
}

test "olaf P Q W E R" {
    var r = try c.Rig.init(.olaf);
    defer r.deinit();
    r.maxFoe();
    r.run(0.05);
    r.fullMp();
    const h = c.hero(r.g, r.me).?;
    const my_hp = c.hp(r.g, r.me).?;
    const full_st = c.st(r.g, r.me).?.*;
    my_hp.hp = my_hp.max * 0.30;
    r.run(0.05);
    const low_st = c.st(r.g, r.me).?.*;
    try expect(low_st.as_pct > full_st.as_pct + 0.90 and low_st.lifesteal > full_st.lifesteal + 0.24);
    my_hp.hp = my_hp.max * 0.50;
    r.run(0.05);
    const as0 = c.st(r.g, r.me).?.as_pct;
    c.atk(r.g, r.me).?.cd = 0.8;
    go(&r, 1, r.myPos(), 0.05);
    try expect(my_hp.shield > 100.0 and c.st(r.g, r.me).?.as_pct >= as0 + 0.75 and c.atk(r.g, r.me).?.cd <= 0.05);
    prep(&r, 6850, true);
    const foe_armor0 = c.st(r.g, r.foe).?.armor;
    const foe_hp0 = r.foeHp(r.foe);
    go(&r, 0, .{ .x = 6850, .y = 7000 }, 0.75);
    try expect(r.foeHp(r.foe) < foe_hp0 and r.hasBuff(r.foe, .slow) and c.st(r.g, r.foe).?.armor < foe_armor0 * 0.85 and h.cd[0] > 4.0 and hasQZone(&r));
    r.g.command(r.me, .{ .move = .{ .x = 6850, .y = 7000 } });
    r.run(1.5);
    r.stop();
    try expect(h.cd[0] <= 2.0 and !hasQZone(&r));
    r.meAt(6400, 7000);
    r.foeAt(6550, 7000);
    const creep = r.g.w.spawnWith(.{ .pos = c.comp.Position{ .p = .{ .x = 6400, .y = 6820 }, .prev = .{ .x = 6400, .y = 6820 } }, .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 }, .health = c.comp.Health{ .hp = 100, .max = 430 }, .stats = c.data.Stats{ .hp = 430, .armor = 0, .mr = 0 }, .buffs = c.comp.Buffs{} });
    r.tick();
    my_hp.hp = my_hp.max * 0.60;
    const hp_before = my_hp.hp;
    go(&r, 2, .{ .x = 6400, .y = 6820 }, 0.35);
    try expect(r.hasFx(.sky_bolt) and r.g.aliveUnit(creep) == null and my_hp.hp >= hp_before - 5.0 and h.cd[2] > 2.0);
    const cd_before = h.cd[2];
    attackRun(&r, 1.0);
    try expect(h.cd[2] < cd_before - 1.5);
    r.run(1.5);
    prep(&r, 6560, true);
    r.fullMp();
    const ad0 = c.st(r.g, r.me).?.ad;
    const ms0 = c.st(r.g, r.me).?.ms;
    _ = c.applyCc(r.g, r.foe, r.me, .stun, 2.0, 1.0);
    try expect(r.hasBuff(r.me, .stun));
    r.cast(3, .{ .x = 6560, .y = 7000 });
    c.pos(r.g, r.me).?.face = 0.0;
    r.run(0.05);
    try expect(!r.hasBuff(r.me, .stun) and r.hasBuff(r.me, .unstoppable) and c.st(r.g, r.me).?.ad > ad0 + 30.0 and c.st(r.g, r.me).?.ms > ms0 * 1.40);
    try expect(!c.applyCc(r.g, r.foe, r.me, .slow, 2.0, 0.50));
    attackRun(&r, 3.3);
    try expect(c.dynConst(h).f[6] > 0.0);
}
