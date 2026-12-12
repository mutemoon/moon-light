const c = @import("common.zig");

const K = .{ .rq_tag = @as(u8, 82), .w_tag = @as(u8, 83), .rq_size = @as(f32, 57.0), .w_r = @as(f32, 675.0), .q_r = @as(f32, 950.0), .q_rad = @as(f32, 280.0), .e_r = @as(f32, 800.0), .e_dur = @as(f32, 2.0) };
pub const def: c.data.HeroDef = .{
    .name = "卡尔玛",
    .title = "扇子妈",
    .role = "法师 / 辅助",
    .lore = "灵魂之火在双扇间流转，既能以光焰灼击来敌，亦能化作庇佑全军的疾风之盾。",
    .passive = .{ "聚集之火", "技能伤害命中敌方英雄时，减少灵魂(R)当前冷却4秒。" },
    .base = .{ .hp = 604, .mp = 374, .hp_regen = 1.1, .mp_regen = 2.6, .ad = 51, .armor = 28, .mr = 30, .attack_speed = 0.625, .ms = 335, .range = 525 },
    .per = .{ .hp = 109, .mp = 40, .hp_regen = 0.11, .mp_regen = 0.16, .ad = 3.3, .armor = 5.0, .mr = 1.3, .as_pct = 0.023 },
    .projectile_speed = 1200,
    .visual_base = .fiora,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .void_staff },
    .abilities = .{
        .{ .name = "内心之火", .desc = "发射在首个命中敌人处爆炸的能量球，造成魔法伤害并减速40%；灵魂强化发射在最大距离也会引爆并留下二段爆发领域。", .kind = .special, .style = .bolt_magic, .cd = 9, .cd_per = 1.0, .mana = 40, .dmg = 60, .dmg_per = 50, .ap = 0.70, .dtype = .magic, .range = K.q_r, .radius = 60, .speed = 1700, .explode = K.q_rad, .windup = 0.25, .recover = 0.05, .cc = .slow, .cc_amt = 0.40, .cc_dur = 1.5 },
        .{ .name = "专注", .desc = "连接目标造成魔法伤害并显形，2秒未断开则再次造成伤害并禁锢；灵魂强化提供两段已损生命治疗并延长禁锢。", .kind = .special, .style = .zone_magic, .cd = 12, .mana = 50, .dmg = 40, .dmg_per = 25, .ap = 0.45, .dtype = .magic, .range = K.w_r, .radius = 825, .windup = 0.25, .recover = 0.05, .cc = .root, .cc_dur = 1.6 },
        .{ .name = "鼓舞", .desc = "为自己或友方英雄提供2秒护盾与40%移速；灵魂强化增加护盾并向周围友军扩散护盾与15%移速。", .kind = .special, .style = .buff_shield, .cd = 10, .cd_per = 0.5, .mana = 60, .range = K.e_r, .shield = 80, .shield_per = 50, .ms_pct = 0.40, .buff_dur = K.e_dur },
        .{ .name = "灵魂", .desc = "强化8秒内的下一个基础技能（游戏开始即拥有1级）；可在受控制期间施放。", .kind = .special, .style = .ult_burst, .cd = 40, .cd_per = 2.0, .mana = 0, .buff_dur = 8.0 },
    },
};

fn mantraRank(h: *const c.comp.Hero) u8 {
    return c.std.math.clamp(@max(@as(u8, 1), h.rank[3]), 1, 4);
}
fn isMantraActive(g: *const c.Game, e: c.Entity) bool {
    return if (c.buf(g, e)) |b| b.has(.empower) else false;
}
fn consumeMantra(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) ?u8 {
    const b = c.buf(g, e) orelse return null;
    if (!b.has(.empower)) return null;
    b.remove(.empower);
    return mantraRank(h);
}
fn renewalHeal(g: *c.Game, e: c.Entity, ap: f32) void {
    if (c.hp(g, e)) |hp| _ = c.healUnit(g, e, e, @max(0.0, hp.max - hp.hp) * (0.17 + 0.01 * (ap / 100.0)));
}
fn applyKarmaShield(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    c.shieldUnit(g, dst, amount, dur);
    if (c.buf(g, dst)) |b| for (&b.list) |*bx| if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
        bx.src = src;
    };
}
fn findWTarget(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const aim_p = cursor orelse my_pos;
    const Best = struct { e: c.Entity = .none, d: f32 = c.std.math.floatMax(f32) };
    var b: [2]Best = @splat(.{});
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) - u.radius > K.w_r) continue;
        const cur_d = p.dist(aim_p);
        const idx: usize = @intFromBool(u.kind != .hero);
        if (cur_d < b[idx].d) b[idx] = .{ .e = r.e, .d = cur_d };
    }
    return if (!b[0].e.isNone() and (cursor == null or b[0].d <= 220 or b[1].e.isNone() or b[0].d <= b[1].d + 80)) b[0].e else b[1].e;
}
fn tickSoulflareProjectiles(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) return;
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (p.src.eql(e) and p.size == K.rq_size) {
            d.pt[0] = pr.get(.pos).p;
            if (p.left <= p.speed * c.dt * 1.1) d.u[1] = 1;
            return;
        }
    }
    d.u[0] = 0;
    const reached_end = d.u[1] != 0;
    d.u[1] = 0;
    const team = c.teamOf(g, e);
    var explode_p = if (reached_end) d.pt[1] else d.pt[0];
    var any_hit_this_tick = false;
    var best_hit_d: f32 = c.std.math.floatMax(f32);
    for (c.effect.queryCircle(g, e, team, explode_p, K.q_rad + 100.0, .{}).slice()) |dst| {
        if (c.hp(g, dst)) |hp| if (hp.last_hit >= g.time - c.dt * 1.5) {
            any_hit_this_tick = true;
            const dp = c.posOf(g, dst);
            const dist = dp.dist(explode_p);
            if (dist < best_hit_d) {
                best_hit_d = dist;
                explode_p = dp;
            }
        };
    }
    if (reached_end and !any_hit_this_tick) _ = c.burstHit(g, e, explode_p, K.q_rad, &def.abilities[0], d.f[0], .{ .dir = d.f[2], .cc = .{ .kind = .slow, .dur = 1.5, .amt = 0.40 } });
    if (any_hit_this_tick or reached_end) {
        g.emit(.{ .area = .{ .p = explode_p, .dir = d.f[2], .radius = K.q_rad, .a = &def.abilities[0], .src = e, .variant = 1 } });
        if (c.spawnZone(g, e, explode_p, K.q_rad, 2.0, .{ .slot = 0, .tag = K.rq_tag })) |f| f.heal = d.f[1];
        g.fx(explode_p, .{ .kind = .telegraph_ring, .dur = 1.5, .radius = K.q_rad, .team = team, .color = c.style.vfx_pal.spectral });
    }
}
fn updateWMark(g: *c.Game, owner: c.Entity, target: c.Entity, new_time: ?f32) void {
    const b = c.buf(g, target) orelse return;
    var changed = false;
    for (&b.list) |*bx| if (bx.kind == .stats and bx.src.eql(owner) and @abs(bx.dur - 83.0) < 0.01) {
        if (new_time) |nt| bx.time = nt else {
            bx.* = .{};
            changed = true;
        }
    };
    if (changed) b.settle();
}
fn tickWTethers(g: *c.Game, e: c.Entity, ap: f32) void {
    const my_pos = c.posOf(g, e);
    for (&g.fields.list) |*f| {
        if (f.kind != .tether or f.tag != K.w_tag or !f.owner.eql(e)) continue;
        const tu = g.aliveUnit(f.target);
        const tpos = if (tu != null) c.posOf(g, f.target) else my_pos;
        if (tu == null or c.kits.realmIsolated(g, e, f.target) or tpos.dist(my_pos) > 825.0) {
            if (tu == null and f.hp_ticks > 0) renewalHeal(g, e, ap);
            updateWMark(g, e, f.target, null);
            f.* = .{};
            continue;
        }
        tu.?.reveal = @max(tu.?.reveal, 0.25);
        if (2.05 - f.left >= 2.0) {
            g.hit(.{ .src = e, .dst = f.target, .amount = f.heal, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[1].style });
            const root_t = f.cc_dur + if (f.hp_ticks > 0) ([4]f32{ 0.0, 0.75, 1.0, 1.25 })[c.rankIdx(f.hp_ticks, 4)] else 0.0;
            if (c.applyCc(g, e, f.target, .root, root_t, 0)) tu.?.reveal = @max(tu.?.reveal, root_t);
            updateWMark(g, e, f.target, root_t);
            if (f.hp_ticks > 0) renewalHeal(g, e, ap);
            g.emit(.{ .area = .{ .p = tpos, .dir = tpos.sub(my_pos).angle(), .radius = 120, .a = &def.abilities[1], .src = e } });
            f.* = .{};
        }
    }
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.rank[3] == 0) h.rank[3] = 1;
    const u = c.unit(g, e) orelse return;
    if (!u.alive) return;
    tickSoulflareProjectiles(g, e, h);
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.tag != K.rq_tag or !f.owner.eql(e)) continue;
        if (2.0 - f.left >= 1.5) {
            _ = c.burstHit(g, e, f.p, K.q_rad, &def.abilities[0], f.heal, .{ .variant = 2 });
            f.* = .{};
            continue;
        }
        for (c.effect.queryCircle(g, e, f.team, f.p, K.q_rad, .{}).slice()) |dst| _ = c.applyCc(g, e, dst, .slow, 0.25, 0.50);
    }
    tickWTethers(g, e, c.statsOf(g, e).ap);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot < 3) c.manaLinear(h.rank[slot], def.abilities[slot].mana, if (slot == 0) 10.0 else 5.0) else 0;
}
pub fn canCast(g: *c.Game, e: c.Entity, _: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    return switch (slot) {
        1 => !findWTarget(g, e, cursor).isNone(),
        3 => !isMantraActive(g, e),
        else => true,
    };
}
pub fn onDamageDealt(_: *c.Game, _: c.Entity, _: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (flags.ability and !flags.proc and tu.kind == .hero and dealt > 0) c.tickDown(&h.cd[3], 4.0);
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const team = c.teamOf(ctx.g, ctx.e);
    const my_pos = c.posOf(ctx.g, ctx.e);
    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(my_pos, ctx.cursor);
            const start = my_pos.add(dir.mul(c.radiusOf(ctx.g, ctx.e)));
            var dmg = ([5]f32{ 60, 110, 160, 210, 260 })[c.rankIdx(ctx.spell.rank, 5)] + 0.70 * ctx.stats.ap;
            var width: f32 = 60.0;
            var size: f32 = 40.0;
            var variant: u8 = 0;
            if (consumeMantra(ctx.g, ctx.e, ctx.h)) |mr| {
                const d = c.dyn(ctx.h);
                const mi = c.rankIdx(mr, 4);
                dmg += ([4]f32{ 40, 100, 160, 220 })[mi] + 0.30 * ctx.stats.ap;
                width = 80.0;
                size = K.rq_size;
                variant = 1;
                d.u[0..2].* = .{ 1, 0 };
                d.pt[0..2].* = .{ start, start.add(dir.mul(K.q_r)) };
                d.f[0..3].* = .{ dmg, ([4]f32{ 40, 130, 220, 310 })[mi] + 0.50 * ctx.stats.ap, dir.angle() };
            }
            _ = c.spawnLinear(ctx.g, ctx.e, ctx.cursor, &def.abilities[0], dmg, .{ .start = start, .dir = dir, .speed = 1700.0, .range = K.q_r, .width = width, .dtype = .magic, .explode = K.q_rad, .color = c.style.moon, .size = size, .vfx_variant = variant });
        },
        1 => {
            const tgt = findWTarget(ctx.g, ctx.e, ctx.cursor);
            if (tgt.isNone()) return;
            const wr = c.rankIdx(ctx.spell.rank, 5);
            const half_dmg = ([5]f32{ 40, 65, 90, 115, 140 })[wr] + 0.45 * ctx.stats.ap;
            ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = half_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            if (c.unit(ctx.g, tgt)) |tu| tu.reveal = @max(tu.reveal, 0.25);
            c.addBuff(ctx.g, tgt, .{ .kind = .stats, .value = 2.0, .time = 2.15, .dur = 83.0, .src = ctx.e });
            const m_rank = consumeMantra(ctx.g, ctx.e, ctx.h) orelse 0;
            if (m_rank > 0) renewalHeal(ctx.g, ctx.e, ctx.stats.ap);
            if (ctx.g.fields.spawnTether(ctx.e, tgt, team, my_pos, 825.0, 2.05, 0, .magic)) |idx| {
                var f = &ctx.g.fields.list[idx];
                f.follow_owner = true;
                f.dur = 2.0;
                f.resolve_pull = false;
                f.slot = ctx.slot;
                f.tag = K.w_tag;
                f.cc_dur = ([5]f32{ 1.6, 1.7, 1.8, 1.9, 2.0 })[wr];
                f.heal = half_dmg;
                f.hp_ticks = m_rank;
            }
        },
        2 => {
            var tgt = ctx.e;
            var best_cur: f32 = my_pos.dist(ctx.cursor);
            for (ctx.g.heroes[team]) |ally| {
                const au = ctx.g.aliveUnit(ally) orelse continue;
                if (!ally.eql(ctx.e) and c.kits.realmIsolated(ctx.g, ctx.e, ally)) continue;
                const p = c.posOf(ctx.g, ally);
                if (p.dist(my_pos) - au.radius > K.e_r) continue;
                const cur_d = p.dist(ctx.cursor);
                if (cur_d < best_cur) {
                    best_cur = cur_d;
                    tgt = ally;
                }
            }
            const base_shield = ([5]f32{ 80, 130, 180, 230, 280 })[c.rankIdx(ctx.spell.rank, 5)] + 0.60 * ctx.stats.ap;
            const tgt_pos = c.posOf(ctx.g, tgt);
            const mantra = consumeMantra(ctx.g, ctx.e, ctx.h);
            const extra = if (mantra) |mr| ([4]f32{ 45, 85, 125, 165 })[c.rankIdx(mr, 4)] + 0.45 * ctx.stats.ap else 0.0;
            applyKarmaShield(ctx.g, ctx.e, tgt, base_shield + extra, K.e_dur);
            c.addBuff(ctx.g, tgt, .{ .kind = .ms, .value = 0.40, .time = K.e_dur, .src = ctx.e });
            ctx.g.emit(.{ .area = .{ .p = tgt_pos, .dir = tgt_pos.sub(my_pos).angle(), .radius = 140, .a = ctx.spell.def, .src = ctx.e, .variant = if (mantra != null) 1 else 0 } });
            if (mantra != null) {
                for (ctx.g.heroes[team]) |ally| {
                    if (ally.eql(tgt)) continue;
                    const au = ctx.g.aliveUnit(ally) orelse continue;
                    if (!ally.eql(ctx.e) and c.kits.realmIsolated(ctx.g, ctx.e, ally)) continue;
                    const ap = c.posOf(ctx.g, ally);
                    if (ap.dist(tgt_pos) - au.radius <= 700.0) {
                        applyKarmaShield(ctx.g, ctx.e, ally, extra, K.e_dur);
                        c.addBuff(ctx.g, ally, .{ .kind = .ms, .value = 0.15, .time = K.e_dur, .src = ctx.e });
                        ctx.g.emit(.{ .area = .{ .p = ap, .dir = ap.sub(tgt_pos).angle(), .radius = 140, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
                    }
                }
                ctx.g.fx(tgt_pos, .{ .kind = .ring, .dur = 0.35, .radius = 700.0, .color = c.style.vfx_pal.spectral });
            }
        },
        3 => {
            c.addBuff(ctx.g, ctx.e, .{ .kind = .empower, .value = 1.0, .time = 8.0, .src = ctx.e });
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = if (c.pos(ctx.g, ctx.e)) |ps| ps.face else 0, .radius = 140, .a = ctx.spell.def, .src = ctx.e } });
        },
        else => {},
    }
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const my_hp = c.hp(ctx.g, ctx.e) orelse return false;
    return switch (ctx.slot) {
        3 => if (!isMantraActive(ctx.g, ctx.e) and (ctx.dist <= 900 or my_hp.hp < my_hp.max * 0.65)) ctx.cast(ctx.p) else false,
        0 => c.aiLead(ctx, 900, 0.2),
        1 => c.aiTarget(ctx, K.w_r),
        2 => if (my_hp.hp < my_hp.max * 0.85 or isMantraActive(ctx.g, ctx.e) or ctx.dist < 500) c.aiSelf(ctx, 750) else false,
        else => false,
    };
}
fn hasFieldTag(g: *c.Game, owner: c.Entity, kind: c.field.Kind, tag: u8, slot: u8) bool {
    for (g.fields.list) |f| if (f.kind == kind and f.tag == tag and f.slot == slot and f.owner.eql(owner)) return true;
    return false;
}
fn kstep(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) f32 {
    const pre = r.foeHp(r.foe);
    r.cast(s, at);
    if (sec <= 0) r.tick() else r.run(sec);
    return pre - r.foeHp(r.foe);
}
fn rearm(r: *c.Rig, foe_x: f32) void {
    c.hero(r.g, r.me).?.cd[3] = 0;
    r.fullMp();
    r.foeAt(foe_x, 7000);
    r.run(0.05);
    r.stop();
}
test "karma P Q W E R" {
    const expect = c.std.testing.expect;
    var r = try c.Rig.init(.karma);
    defer r.deinit();
    r.maxFoe();
    rearm(&r, 6800);
    const h = c.hero(r.g, r.me).?;
    _ = kstep(&r, 3, r.myPos(), 0);
    const r_cd_start = h.cd[3];
    try expect(mantraRank(h) >= 1 and r_cd_start > 25.0);
    try expect(kstep(&r, 0, r.foePos(), 0.8) > 0 and r.hasBuff(r.foe, .slow) and hasFieldTag(r.g, r.me, .ground_zone, K.rq_tag, 0) and r.hasFx(.telegraph_ring));
    const hp_after_init = r.foeHp(r.foe);
    r.run(1.6);
    try expect(r.foeHp(r.foe) < hp_after_init and h.cd[3] < r_cd_start - 7.0);
    rearm(&r, 6700);
    const php = c.hp(r.g, r.me).?;
    php.hp = php.max * 0.4;
    _ = kstep(&r, 3, r.myPos(), 0);
    _ = kstep(&r, 1, r.foePos(), 0.4);
    const hp_after_first_heal = r.myHp();
    var saw_w_mark = false;
    for (c.buf(r.g, r.foe).?.list) |bx| saw_w_mark = saw_w_mark or (bx.kind == .stats and bx.src.eql(r.me) and @abs(bx.dur - 83.0) < 0.01 and @abs(bx.value - 2.0) < 0.02);
    try expect(hp_after_first_heal > php.max * 0.4 + 50 and hasFieldTag(r.g, r.me, .tether, K.w_tag, 1) and saw_w_mark);
    r.run(2.0);
    try expect(r.myHp() > hp_after_first_heal + 50 and r.hasBuff(r.foe, .root));
    rearm(&r, 7600);
    r.g.teleport(r.ally, .{ .x = 6700, .y = 7000 });
    _ = kstep(&r, 3, r.myPos(), 0);
    _ = kstep(&r, 2, r.myPos(), 0.1);
    var ally_has_karma_src = false;
    for (c.buf(r.g, r.ally).?.list) |bx| ally_has_karma_src = ally_has_karma_src or (bx.kind == .shield and bx.src.eql(r.me));
    try expect(c.hp(r.g, r.me).?.shield > 300 and r.hasBuff(r.me, .ms) and c.hp(r.g, r.ally).?.shield > 100 and r.hasBuff(r.ally, .ms) and ally_has_karma_src);
}
