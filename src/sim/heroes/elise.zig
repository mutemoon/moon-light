const c = @import("common.zig");

const K = .{ .hq_r = 575.0, .hw_r = 950.0, .hw_rad = 240.0, .hw_tag = @as(u8, 2), .he_r = 1100.0, .sq_r = 475.0, .rap_r = 750.0, .rap_air = 1.5, .rap_asc = 0.16, .rap_desc = 0.20, .sp_tag = @as(u8, 1) };

pub const def: c.data.HeroDef = .{
    .name = "伊莉丝",
    .title = "蜘蛛女皇",
    .role = "刺客",
    .lore = "人类与蜘蛛双形态猎手，人类形态积累幼虫控制目标，化作蜘蛛率领群蛛收割。",
    .passive = .{ "蜘蛛女王", "人类形态技能命中积累蜘蛛幼虫（最多2-5只）；蜘蛛形态普攻附带魔法伤害与治疗并召唤幼虫协同作战。" },
    .base = .{ .hp = 620, .mp = 324, .hp_regen = 5.5, .mp_regen = 6.0, .ad = 55, .armor = 30, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 550 },
    .per = .{ .hp = 109, .mp = 50, .hp_regen = 0.6, .mp_regen = 0.8, .ad = 3.0, .armor = 4.9, .mr = 1.3, .as_pct = 0.0175 },
    .projectile_speed = 1600,
    .visual_base = .irelia,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .zhonyas, .rabadons, .void_staff, .riftmaker },
    .abilities = .{
        .{ .name = "神经毒素", .desc = "向目标发射毒素，造成魔法伤害与基于目标当前生命值的额外伤害。", .kind = .special, .style = .bolt_magic, .cd = 6, .mana = 80, .dmg = 40, .dmg_per = 30, .dtype = .magic, .range = K.hq_r, .speed = 1800, .windup = 0.2, .recover = 0.1 },
        .{ .name = "自爆蜘蛛", .desc = "放出狂暴蜘蛛搜寻敌人并引爆，造成范围魔法伤害。", .kind = .special, .style = .summon_cast, .cd = 12, .mana = 60, .dmg = 60, .dmg_per = 45, .ap = 0.95, .dtype = .magic, .range = K.hw_r, .radius = K.hw_rad, .windup = 0.2, .recover = 0.1 },
        .{ .name = "结茧", .desc = "发射蛛网眩晕命中的首个敌人1.6秒-2.4秒。", .kind = .special, .style = .ult_control, .cd = 12, .cd_per = 0.5, .mana = 50, .dtype = .magic, .range = K.he_r, .radius = 55, .speed = 1600, .windup = 0.2, .recover = 0.1, .cc = .stun, .cc_dur = 1.6 },
        .{ .name = "蜘蛛形态", .desc = "化身蜘蛛进入近战形态，获得25移动速度并召唤已积蓄的蜘蛛幼虫。", .kind = .special, .style = .ult_burst, .cd = 4, .mana = 0, .windup = 0, .recover = 0 },
    },
    .alt_abilities = .{
        .{ .name = "剧毒之蜇", .desc = "突进撕咬目标，造成基于目标已损失生命值的魔法伤害并指挥幼虫集火。", .kind = .special, .style = .dash_strike, .cd = 6, .mana = 0, .dmg = 60, .dmg_per = 30, .dtype = .magic, .range = K.sq_r, .speed = 1400, .windup = 0.1, .recover = 0.1 },
        .{ .name = "掠行狂暴", .desc = "3秒内大幅提升自身与蜘蛛幼虫攻击速度，并在普攻命中时治疗自身。", .kind = .special, .style = .buff_haste, .cd = 10, .mana = 0, .windup = 0, .recover = 0, .buff_dur = 3.0 },
        .{ .name = "盘绕之网", .desc = "跃向空中获得1.5秒不可选中状态，随后落向目标或指定点。", .kind = .special, .style = .vault, .cd = 22, .cd_per = 1.5, .mana = 0, .range = K.rap_r, .windup = 0, .recover = 0.1 },
        .{ .name = "人类形态", .desc = "恢复人类远程形态并收回存活的蜘蛛幼虫。", .kind = .special, .style = .ult_burst, .cd = 4, .mana = 0, .windup = 0, .recover = 0 },
    },
    .alt_form = .{ .range_delta = -425, .proj_speed = 0, .stats = .{ .ms = 25 } },
};

fn levelTier(level: u8) u8 {
    return if (level >= 16) 3 else if (level >= 11) 2 else if (level >= 6) 1 else 0;
}
fn rF(r: u8) f32 {
    return @floatFromInt(@max(@as(u8, 1), r) - 1);
}
fn spawnSpiderlingSwarm(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const cap = 2 + levelTier(h.level);
    const existing = c.summon.countOwned(g, e, K.sp_tag);
    const wanted = @min(cap, d.u[0]);
    if (wanted <= existing) return;
    const st = c.st(g, e).?.*;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const tier: f32 = @floatFromInt(levelTier(h.level));
    const to_spawn = wanted - existing;
    for (0..to_spawn) |idx| {
        const ang = @as(f32, @floatFromInt(idx)) * (c.std.math.tau / @as(f32, @floatFromInt(@max(@as(u8, 1), to_spawn))));
        _ = c.summon.spawn(g, .{ .owner = e, .team = team, .kind = .pet, .p = pos.add(c.Vec2.fromAngle(ang).mul(55.0)), .hp = 90.0 + 35.0 * tier, .ad = 8.0 + 6.0 * tier + 0.15 * st.ap, .armor = 30, .mr = 50, .ms = 355, .range = 100, .attack_speed = 1.0, .radius = 22, .ttl = 60.0, .leash = 900, .tag = K.sp_tag });
    }
    d.u[0] = wanted;
    c.summon.killOldest(g, e, K.sp_tag, cap);
}
fn clampRappelPoint(origin: c.Vec2, target_p: c.Vec2) c.Vec2 {
    const delta = target_p.sub(origin);
    return if (delta.len() <= K.rap_r) target_p else origin.add(delta.norm().mul(K.rap_r));
}
fn resolveRappelDest(g: *c.Game, d: *const c.kits.DynState) c.Vec2 {
    var dest = d.pt[0];
    if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null) {
        const ep = c.posOf(g, d.ent[0]);
        if (ep.dist(d.pt[1]) <= K.rap_r + 80.0) dest = ep;
    }
    return g.nav.snap(clampRappelPoint(d.pt[1], dest));
}
fn setRappelTarget(g: *c.Game, e: c.Entity, d: *c.kits.DynState, origin: c.Vec2, cursor: c.Vec2) void {
    const enemy = c.nearestEnemy(g, e, cursor, 200);
    if (!enemy.isNone() and c.posOf(g, enemy).dist(origin) <= K.rap_r + 80.0) {
        d.ent[0] = enemy;
        d.pt[0] = c.posOf(g, enemy);
    } else {
        d.ent[0] = .none;
        d.pt[0] = clampRappelPoint(origin, cursor);
    }
}
fn setPosStop(g: *c.Game, e: c.Entity, dest: c.Vec2, from: ?c.Vec2) void {
    if (c.pos(g, e)) |pos| {
        pos.p = dest;
        pos.prev = dest;
        if (from) |f| if (dest.dist(f) > 1.0) {
            pos.face = dest.sub(f).angle();
        };
    }
    if (c.mov(g, e)) |m| c.movement.stop(m);
}
fn beginRappelDescent(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[4] >= 4) return;
    const dest = resolveRappelDest(g, d);
    d.pt[0] = dest;
    setPosStop(g, e, dest, d.pt[1]);
    d.u[6] = 0;
    d.u[4] = 4;
    d.f[2] = K.rap_desc;
    g.emit(.{ .area = .{ .p = dest, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 120.0, .a = &def.alt_abilities.?[2], .src = e, .variant = 2 } });
}
fn finishRappel(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[2] <= 0) return;
    d.f[2] = 0;
    d.u[4] = 0;
    d.u[6] = 0;
    const dest = resolveRappelDest(g, d);
    d.ent[0] = .none;
    setPosStop(g, e, dest, null);
    d.f[3] = 5.0;
    var sq = g.w.query(&.{ .summon, .unit, .pos });
    while (sq.next()) |sr| {
        const s = sr.get(.summon);
        if (!sr.get(.unit).alive or !s.owner.eql(e) or s.tag != K.sp_tag) continue;
        const sp = sr.get(.pos);
        sp.p = dest;
        sp.prev = dest;
    }
    g.emit(.{ .area = .{ .p = dest, .dir = if (c.pos(g, e)) |ps| ps.face else 0, .radius = 150.0, .a = &def.alt_abilities.?[2], .src = e, .variant = 1 } });
}
fn resolveSpiderQ(g: *c.Game, e: c.Entity, tgt: c.Entity, rank: u8, ap: f32) void {
    if (tgt.isNone() or g.aliveUnit(tgt) == null) return;
    const thp = c.hp(g, tgt) orelse return;
    const tu = c.unit(g, tgt) orelse return;
    const r = rF(rank);
    var bonus = @max(0.0, thp.max - thp.hp) * (0.08 + 0.0003 * ap);
    if (tu.kind.wild()) bonus = @min(bonus, 150.0 + 50.0 * r);
    const tp = c.posOf(g, tgt);
    const pos = c.posOf(g, e);
    g.hit(.{ .src = e, .dst = tgt, .amount = (60.0 + 30.0 * r) + bonus, .dtype = .magic, .flags = .{ .ability = true }, .style = def.alt_abilities.?[0].style, .variant = 1 });
    g.emit(.{ .area = .{ .p = tp.add(c.dirTo(tp, pos).mul(25.0)), .dir = c.dirTo(pos, tp).angle(), .radius = 120.0, .a = &def.alt_abilities.?[0], .src = e, .variant = 1 } });
    var sq = g.w.query(&.{ .summon, .unit, .order });
    while (sq.next()) |sr| if (sr.get(.unit).alive and sr.get(.summon).owner.eql(e) and sr.get(.summon).tag == K.sp_tag) {
        sr.get(.order).* = .{ .kind = .attack, .target = tgt };
    };
}
pub fn castVariant(h: *const c.comp.Hero, _: u8) u8 {
    return h.spell.form;
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.rank[3] == 0) h.rank[3] = 1;
    const d = c.dyn(h);
    d.u[3] = h.spell.form;
    c.tickDown(&d.f[1], c.dt);
    c.tickDown(&d.f[3], c.dt);
    if (d.u[5] != 0 and (if (c.mov(g, e)) |m| m.dash_t <= 0 else true)) {
        d.u[5] = 0;
        const tgt = d.ent[1];
        d.ent[1] = .none;
        if (g.aliveUnit(e) != null) resolveSpiderQ(g, e, tgt, d.u[7], d.f[4]);
    }
    if (d.f[2] > 0) {
        d.f[2] -= c.dt;
        if (d.f[2] <= 0) {
            d.f[2] = 0.001;
            finishRappel(g, e, h);
        } else if (d.u[4] < 4) {
            const elapsed = K.rap_air - d.f[2];
            if (d.f[2] <= K.rap_desc) beginRappelDescent(g, e, h) else d.u[4] = if (elapsed < K.rap_asc * 0.5) 1 else if (elapsed < K.rap_asc) 2 else 3;
        } else d.u[4] = if (d.f[2] > K.rap_desc * 0.75) 4 else if (d.f[2] > K.rap_desc * 0.50) 5 else if (d.f[2] > K.rap_desc * 0.25) 6 else 7;
    }
    const team = c.teamOf(g, e);
    var sq = g.w.query(&.{ .summon, .unit, .pos });
    while (sq.next()) |sr| {
        const s = sr.get(.summon);
        const su = sr.get(.unit);
        if (!su.alive or !s.owner.eql(e) or s.tag != K.hw_tag) continue;
        const sp = sr.get(.pos).p;
        if (!c.effect.nearestTarget(g, e, team, sp, 105.0, .{}).isNone() or s.ttl <= c.dt * 1.5) {
            const dmg = s.explode_dmg;
            s.explode_dmg = 0;
            if (dmg > 0 and s.explode_radius > 0) {
                for (c.effect.queryCircle(g, sr.e, team, sp, s.explode_radius, .{}).slice()) |dst| g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = s.explode_dtype, .flags = .{ .ability = true }, .style = def.abilities[1].style, .variant = 0 });
                g.emit(.{ .area = .{ .p = sp, .dir = sr.get(.pos).face, .radius = K.hw_rad, .a = &def.abilities[1], .src = e, .variant = 0 } });
            }
            su.alive = false;
            g.w.kill(sr.e);
        }
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (h.spell.form == 1 and d.f[1] > 0) s.as_pct += 0.60 + 0.20 * rF(d.u[1]);
}
pub fn untargetable(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[2] > 0;
}
fn spiderTierVal(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, target: c.Entity, base: f32, step: f32, ap_k: f32) ?f32 {
    if (h.spell.form != 1) return null;
    const tu = c.unit(g, target) orelse return null;
    if (tu.kind.structure()) return null;
    const d = c.dynConst(h);
    const pmult: f32 = if (d.f[3] <= 0) 1.0 else 1.40 + 0.15 * rF(d.u[2]);
    return (base + step * @as(f32, @floatFromInt(levelTier(h.level))) + ap_k * c.st(g, e).?.ap) * pmult;
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const magic = spiderTierVal(g, e, h, target, 12.0, 10.0, 0.15) orelse return .{};
    const frenzy = c.dynConst(h).f[1] > 0;
    return .{ .magic_bonus = magic, .hit_style = if (frenzy) def.alt_abilities.?[1].style else .arc_slash, .vfx_variant = if (frenzy) 1 else 0 };
}
pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = c.hero(g, e) orelse return;
    var heal_amt = spiderTierVal(g, e, h, target, 6.0, 2.0, 0.08) orelse return;
    const d = c.dynConst(h);
    if (d.f[1] > 0) {
        heal_amt += 4.0 + 2.0 * rF(d.u[1]) + 0.08 * c.st(g, e).?.ap;
        const pos = c.posOf(g, e);
        g.emit(.{ .area = .{ .p = pos, .dir = c.dirTo(pos, c.posOf(g, target)).angle(), .radius = 120.0, .a = &def.alt_abilities.?[1], .src = e, .variant = 2 } });
    }
    _ = c.healUnit(g, e, e, heal_amt);
}
pub fn onDamageDealt(_: *c.Game, _: c.Entity, _: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    if (h.spell.form == 0 and flags.ability and !tu.kind.structure()) {
        const d = c.dyn(h);
        if (d.u[0] < 2 + levelTier(h.level)) d.u[0] += 1;
    }
}
pub fn canCast(_: *c.Game, _: c.Entity, h: *const c.comp.Hero, _: u8, _: ?c.Vec2) bool {
    return c.dynConst(h).f[2] <= 0;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (h.spell.form != 1 or slot != 2 or d.f[2] <= 0) return false;
    if (d.u[4] >= 4) return true;
    setRappelTarget(g, e, d, d.pt[1], cursor);
    beginRappelDescent(g, e, h);
    return true;
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, p: c.Vec2) bool {
    const h = c.hero(g, e) orelse return false;
    const d = c.dyn(h);
    if (d.f[2] <= 0) return false;
    d.ent[0] = .none;
    d.pt[0] = clampRappelPoint(d.pt[1], p);
    return true;
}
fn findSpellTgt(g: *c.Game, e: c.Entity, pos: c.Vec2, cur: c.Vec2, r: f32, slop: f32) c.Entity {
    const tgt = c.nearestEnemy(g, e, cur, 200);
    return if (!tgt.isNone() and c.posOf(g, tgt).dist(pos) <= r + slop) tgt else c.nearestEnemy(g, e, pos, r);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const face = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0;
    const team = c.teamOf(ctx.g, ctx.e);
    if (ctx.slot == 3) {
        c.spellbook.toggleForm(ctx.g, ctx.e);
        d.u[3] = ctx.h.spell.form;
        const r_cd = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
        ctx.h.cd[3] = r_cd;
        ctx.h.cd_max[3] = r_cd;
        if (ctx.h.spell.form == 1) spawnSpiderlingSwarm(ctx.g, ctx.e, ctx.h) else {
            d.u[0] = @min(2 + levelTier(ctx.h.level), @max(d.u[0], c.summon.countOwned(ctx.g, ctx.e, K.sp_tag)));
            c.summon.killOldest(ctx.g, ctx.e, K.sp_tag, 0);
        }
        ctx.g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 140.0, .a = &def.abilities[3], .src = ctx.e, .variant = ctx.h.spell.form } });
        return;
    }
    if (ctx.h.spell.form == 0) {
        if (ctx.slot == 0) {
            const tgt = findSpellTgt(ctx.g, ctx.e, pos, ctx.cursor, K.hq_r, 40.0);
            const base = 40.0 + 30.0 * rF(ctx.spell.rank);
            if (!tgt.isNone()) {
                const thp = c.hp(ctx.g, tgt) orelse return;
                const tu = c.unit(ctx.g, tgt) orelse return;
                var pct_dmg = thp.hp * (0.04 + 0.0003 * ctx.stats.ap);
                if (tu.kind.wild()) pct_dmg = @min(pct_dmg, 75.0 + 25.0 * rF(ctx.spell.rank));
                _ = c.spawnHoming(ctx.g, ctx.e, tgt, ctx.spell.def, base + pct_dmg, .{ .start = pos, .speed = 1800, .dtype = .magic, .size = 24, .vfx_slot = 0, .vfx_variant = 0, .hit_style = ctx.spell.def.style });
            } else _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, base, 1800, K.hq_r, 40, false);
        } else if (ctx.slot == 1) {
            const dir = c.dirTo(pos, ctx.cursor);
            const spawn_p = pos.add(dir.mul(@min(pos.dist(ctx.cursor), 100.0)));
            const exp_dmg = 60.0 + 45.0 * rF(ctx.spell.rank) + 0.95 * ctx.stats.ap;
            c.summon.killOldest(ctx.g, ctx.e, K.hw_tag, 0);
            _ = c.summon.spawn(ctx.g, .{ .owner = ctx.e, .team = team, .kind = .pet, .p = spawn_p, .hp = 200, .ad = 0, .ms = 450, .range = 80, .attack_speed = 1.0, .radius = 28, .ttl = 3.0, .leash = K.hw_r, .explode_dmg = exp_dmg, .explode_radius = K.hw_rad, .explode_dtype = .magic, .untargetable = true, .tag = K.hw_tag });
            ctx.g.emit(.{ .area = .{ .p = spawn_p, .dir = dir.angle(), .radius = 90.0, .a = ctx.spell.def, .src = ctx.e, .variant = 3 } });
        } else if (ctx.slot == 2) _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, ctx.spell.def, 0, 1600, K.he_r, 55, false);
    } else if (ctx.slot == 0) {
        const tgt = findSpellTgt(ctx.g, ctx.e, pos, ctx.cursor, K.sq_r, 50.0);
        const dest = if (tgt.isNone()) ctx.cursor else if (pos.dist(c.posOf(ctx.g, tgt)) > 45.0) c.posOf(ctx.g, tgt).sub(c.dirTo(pos, c.posOf(ctx.g, tgt)).mul(42.0)) else c.posOf(ctx.g, tgt);
        const dashed = c.dashUnit(ctx.g, ctx.e, .{ .cursor = dest, .range = K.sq_r, .speed = 1400, .slot = 255, .wall_mode = .cross_if_landable, .arc_h = 1.15 });
        if (!tgt.isNone() and dashed) {
            d.u[5] = 1;
            d.u[7] = ctx.spell.rank;
            d.f[4] = ctx.stats.ap;
            d.ent[1] = tgt;
        } else if (!tgt.isNone()) resolveSpiderQ(ctx.g, ctx.e, tgt, ctx.spell.rank, ctx.stats.ap);
    } else if (ctx.slot == 1) {
        d.u[1] = ctx.spell.rank;
        d.f[1] = 3.0;
        const as_bonus = 0.60 + 0.20 * rF(ctx.spell.rank);
        var sq = ctx.g.w.query(&.{ .summon, .unit, .buffs });
        while (sq.next()) |sr| if (sr.get(.unit).alive and sr.get(.summon).owner.eql(ctx.e) and sr.get(.summon).tag == K.sp_tag) sr.get(.buffs).add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = 3.0 });
        if (c.atk(ctx.g, ctx.e)) |at| at.cd = 0;
        ctx.g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 150.0, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
    } else if (ctx.slot == 2) {
        d.u[2] = ctx.spell.rank;
        d.pt[1] = pos;
        setRappelTarget(ctx.g, ctx.e, d, pos, ctx.cursor);
        d.f[2] = K.rap_air;
        d.u[4] = 1;
        d.u[6] = 1;
        if (c.mov(ctx.g, ctx.e)) |m| c.movement.stop(m);
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    if (ctx.h.spell.form == 0) {
        if (ctx.slot == 2) return c.aiLead(ctx, K.he_r * 0.9, 0.2);
        if (ctx.slot == 0) return c.aiTarget(ctx, K.hq_r);
        if (ctx.slot == 1) return c.aiLead(ctx, K.hw_r * 0.85, 0.2);
        return if (ctx.slot == 3 and (ctx.ehp.hp < ctx.ehp.max * 0.85 or ctx.h.cd[0] > 0)) c.aiSelf(ctx, K.sq_r) else false;
    }
    if (ctx.slot == 0) return c.aiTarget(ctx, K.sq_r);
    if (ctx.slot == 1) return c.aiSelf(ctx, ctx.st.range + 100);
    if (ctx.slot == 2) return c.aiBand(ctx, ctx.st.range + 150, K.rap_r, ctx.tp);
    return if (ctx.slot == 3 and ctx.dist > K.sq_r + 120) ctx.cast(ctx.p) else false;
}

test "elise kit" {
    if (!@hasField(c.data.HeroKind, "elise")) {
        try c.std.testing.expect(def.alt_abilities != null and def.alt_form != null and def.projectile_speed == 1600 and def.alt_form.?.range_delta == -425 and def.alt_form.?.proj_speed == 0);
        return;
    }
    var r = try c.Rig.init(@field(c.data.HeroKind, "elise"));
    defer r.deinit();
    const h = c.hero(r.g, r.me).?;
    const d = &h.kit.dyn;
    try c.std.testing.expect(h.spell.form == 0 and castVariant(h, 0) == 0 and c.st(r.g, r.me).?.range == 550);
    r.meAt(6400, 7000);
    r.foeAt(6850, 7000);
    var hp0 = r.foeHp(r.foe);
    r.cast(2, r.foePos());
    r.run(0.6);
    try c.std.testing.expect(r.hasBuff(r.foe, .stun));
    r.cast(0, r.foePos());
    r.cast(1, r.foePos());
    r.run(1.5);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0 and d.u[0] >= 1);
    r.cast(3, r.myPos());
    r.run(0.2);
    try c.std.testing.expect(h.spell.form == 1 and d.u[3] == 1 and castVariant(h, 0) == 1 and c.st(r.g, r.me).?.range == 125 and c.summon.countOwned(r.g, r.me, K.sp_tag) >= 1);
    r.cast(2, r.foePos());
    r.run(0.5);
    try c.std.testing.expect(untargetable(r.g, r.me, h) and d.u[4] == 3 and d.u[6] == 1);
    r.run(1.2);
    try c.std.testing.expect(!untargetable(r.g, r.me, h) and d.u[4] == 0);
    r.meAt(6550, 7000);
    hp0 = r.foeHp(r.foe);
    r.cast(1, r.myPos());
    r.run(0.05);
    try c.std.testing.expectEqual(@as(u8, 1), modifyBasicAttack(r.g, r.me, h, r.foe).vfx_variant);
    r.cast(0, r.foePos());
    r.run(0.5);
    try c.std.testing.expect(r.foeHp(r.foe) < hp0 and d.u[5] == 0);
}
