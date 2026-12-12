const c = @import("common.zig");

const K = .{ .w_len = @as(f32, 2520), .w_w = @as(f32, 45), .e_tag = @as(u8, 1), .r_len = @as(f32, 3500) };
pub const def: c.data.HeroDef = .{
    .name = "烬",
    .title = "艺术家",
    .role = "射手",
    .lore = "将杀戮编排为四幕悲剧的执念枪手，每一枚弹药都落于精确的韵脚。",
    .passive = .{ "低语", "攻速固定且随等级成长，将额外攻速与暴击率转化为攻击力；第四发子弹必定暴击并造成目标已损失生命值斩杀物理伤害，暴击获得爆发移速。" },
    .base = .{ .hp = 655, .mp = 300, .hp_regen = 3.75, .mp_regen = 6.0, .ad = 59, .armor = 24, .mr = 30, .attack_speed = 0.625, .ms = 330, .range = 550, .crit_dmg = -0.25 },
    .per = .{ .hp = 107, .mp = 50, .hp_regen = 0.55, .mp_regen = 0.8, .ad = 4.7, .armor = 4.7, .mr = 1.3 },
    .projectile_speed = 2200,
    .visual_base = .camille,
    .resource = .ammo,
    .ammo_max = 4,
    .reload_time = 2.5,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .eclipse, .bastionbreaker },
    .abilities = .{
        .{ .name = "曼舞手雷", .desc = "向目标投掷手雷，造成物理伤害并最多弹跳至4个附近敌人；每当手雷击杀一个目标，后续伤害提升35%。", .kind = .special, .style = .bolt_phys, .cd = 7, .cd_per = 0.5, .mana = 40, .dmg = 44, .dmg_per = 25, .ad = 0.44, .ap = 0.60, .dtype = .physical, .range = 550, .radius = 450, .windup = 0.25, .recover = 0.15 },
        .{ .name = "致命枪火", .desc = "射出超远距离穿透弹道，对路径敌人造成物理伤害（对小兵降低25%），命中近期受创标记的敌方英雄将其禁锢并获得爆发移速。", .kind = .special, .style = .ult_control, .cd = 12, .mana = 50, .dmg = 70, .dmg_per = 35, .ad = 0.50, .dtype = .physical, .range = 2520, .radius = 45, .windup = 0.75, .recover = 0.15 },
        .{ .name = "万众倾倒", .desc = "布设最多2层充能的隐形莲华陷阱，触发后先减速再延迟引发范围魔法爆炸；击杀敌方英雄时会在原地绽放陷阱。", .kind = .special, .style = .zone_magic, .cd = 2, .mana = 30, .dmg = 20, .dmg_per = 60, .ad = 1.20, .ap = 1.00, .dtype = .magic, .range = 750, .radius = 260, .windup = 0.25, .recover = 0.15 },
        .{ .name = "完美谢幕", .desc = "进入10秒狙击架势并可再次施放4次超远距离子弹，减速目标并附带最高300%已损失生命值斩杀，第四发必定暴击且基础伤害翻倍。", .kind = .special, .style = .ult_burst, .cd = 120, .cd_per = 15, .mana = 100, .dmg = 64, .dmg_per = 64, .ad = 0.25, .dtype = .physical, .range = 3500, .radius = 75, .windup = 0.25, .recover = 0.15 },
    },
};

fn markTarget(g: *c.Game, h: *c.comp.Hero, dst: c.Entity) void {
    const dh = c.hero(g, dst) orelse return;
    if (c.teamOf(g, dst) != 255 and dh.slot < c.game.team_size) h.kit.dyn.f[1 + dh.slot] = @max(h.kit.dyn.f[1 + dh.slot], g.time + 4.0);
}
fn isMarked(g: *c.Game, h: *const c.comp.Hero, my_team: u8, dst: c.Entity) bool {
    const dh = c.hero(g, dst) orelse return false;
    return c.teamOf(g, dst) != my_team and dh.slot < c.game.team_size and h.kit.dyn.f[1 + dh.slot] > g.time;
}
fn grantCritMs(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) void {
    var bonus: f32 = 0;
    for (h.items) |it| bonus += c.data.item(it).stats.as_pct;
    if (c.buf(g, e)) |b| for (b.list) |x| if (x.kind == .stats or x.kind == .lunar or x.kind == .ember) {
        bonus += x.stats.as_pct;
    };
    c.addBuff(g, e, .{ .kind = .ms, .value = 0.14 + 0.44 * @max(0.0, bonus), .time = 2.0 });
}
fn bloomTrap(g: *c.Game, e: c.Entity, h: *c.comp.Hero, pos: c.Vec2) void {
    const st = c.st(g, e).?.*;
    const dmg = 20.0 + 60.0 * @as(f32, @floatFromInt(@max(1, h.rank[2]) - 1)) + 1.20 * st.ad + 1.00 * st.ap;
    const my_team = c.teamOf(g, e);
    for (c.effect.queryCircle(g, e, my_team, pos, 260, .{}).slice()) |dst| {
        _ = c.applyCc(g, e, dst, .slow, 2.0, 0.35);
        markTarget(g, h, dst);
    }
    const ab = &def.abilities[2];
    _ = g.w.spawnWith(.{ .pos = c.comp.Position{ .p = pos, .prev = pos }, .zone = c.comp.Zone{ .src = e, .team = my_team, .ability = ab, .dmg = dmg, .delay = 2.0, .total_delay = 2.0, .ticks = 1 } });
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 260, .a = ab, .src = e, .variant = 1 } });
    g.fx(pos, .{ .kind = .telegraph_ring, .dur = 2.0, .radius = 260, .inner = 65, .team = my_team, .color = c.style.vfx_pal.rose });
}
fn pickQEnemy(g: *c.Game, src: c.Entity, center: c.Vec2, max_r: f32, ref: c.Vec2, seen: [3]c.Entity, sub_radius: bool) c.Entity {
    var best: c.Entity = .none;
    var best_d: f32 = c.std.math.floatMax(f32);
    const my_team = c.teamOf(g, src);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.targetable(r.e, my_team) or c.kits.realmIsolated(g, src, r.e)) continue;
        var skip = false;
        for (seen) |s| skip = skip or (!s.isNone() and s.eql(r.e));
        if (skip) continue;
        const tp = r.get(.pos).p;
        const d = tp.dist(ref) - if (sub_radius) tu.radius else 0;
        if (tp.dist(center) - tu.radius <= max_r and d < best_d) {
            best_d = d;
            best = r.e;
        }
    }
    return best;
}
fn spawnQArcProj(g: *c.Game, e: c.Entity, from: c.Vec2, to: c.Vec2, travel: f32, bounce_idx: u8) void {
    const delta = to.sub(from);
    const dist = @max(delta.len(), 12.0);
    _ = c.spawnLinear(g, e, to, &def.abilities[0], 0, .{ .start = from, .dir = delta.mul(1.0 / dist), .speed = dist / @max(travel, c.dt), .range = dist, .width = 24, .dtype = .magic, .color = c.style.moon, .blockable = false, .reflectable = false, .no_collide = true, .arc_h = if (bounce_idx == 1) 1.55 else 2.0, .vfx_variant = bounce_idx });
}
fn bounceNext(g: *c.Game, e: c.Entity, d: *c.kits.DynState, dead: bool) void {
    if (dead) d.u[1] +|= 1;
    d.u[0] -= 1;
    const next_t: c.Entity = if (d.u[0] > 0) pickQEnemy(g, e, d.pt[0], 450, d.pt[0], .{ d.ent[1], d.ent[2], d.ent[3] }, true) else .none;
    if (next_t.isNone()) {
        d.u[0] = 0;
        d.ent[0] = .none;
        return;
    }
    d.ent[0] = next_t;
    const np = c.posOf(g, next_t);
    const travel = c.std.math.clamp(d.pt[0].dist(np) / 850.0, 0.24, 0.42);
    d.f[6] = travel;
    spawnQArcProj(g, e, d.pt[0], np, travel, 5 - d.u[0]);
}
pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const my_team = c.teamOf(g, e);
    if (my_team > 1) return;
    if (h.rank[2] > 0) {
        const ec = 24.0 - 2.5 * @as(f32, @floatFromInt(@max(1, h.rank[2]) - 1));
        if (h.spell.charges[2].max <= 1) c.spellbook.initCharges(h, 2, 2, ec, 2) else h.spell.charges[2].recharge = ec;
    }
    for (g.heroes[1 - my_team], 0..) |fe, slot| {
        if (g.aliveUnit(fe) == null) continue;
        const hp = c.hp(g, fe) orelse continue;
        for (hp.credits) |cr| if (!cr.hero.isNone() and cr.time > g.time - 0.15 and c.teamOf(g, cr.hero) == my_team) {
            if (slot < c.game.team_size) d.f[1 + slot] = @max(d.f[1 + slot], g.time + 4.0);
            break;
        };
    }
    if (d.u[7] > 0) {
        if (d.f[11] > 0) {
            const o = c.ord(g, e);
            if (o != null and o.?.kind == .attack) d.f[11] = 0;
        } else if (d.u[7] < def.ammo_max and g.time - d.f[0] >= 10.0) d.f[11] = def.reload_time;
    }
    if (d.u[6] == 1) {
        d.u[6] = 0;
        if (h.cast.slot == 1 and h.cast.t > 0) {
            const w_pos = c.posOf(g, e);
            const w_dir = c.dirTo(w_pos, h.cast.at);
            g.fx(w_pos, .{ .kind = .telegraph_rect, .dur = @max(h.cast.t, 0.05), .radius = K.w_len, .width = K.w_w, .dir = w_dir.angle(), .to = w_pos.add(w_dir.mul(K.w_len)), .team = my_team, .color = c.style.vfx_pal.violet });
        }
    }
    if (d.u[0] != 0) {
        if (d.u[2] == 1) {
            d.u[2] = 0;
            bounceNext(g, e, d, g.aliveUnit(d.ent[0]) == null);
        } else {
            d.f[6] -= c.dt;
            if (d.f[6] <= 0) {
                const target = d.ent[0];
                for (1..4) |idx| if (d.ent[idx].isNone()) {
                    d.ent[idx] = target;
                    break;
                };
                if (g.aliveUnit(target) != null) {
                    const prev_p = d.pt[0];
                    d.pt[0] = c.posOf(g, target);
                    g.hit(.{ .src = e, .dst = target, .amount = d.f[7] * (1.0 + 0.35 * @as(f32, @floatFromInt(d.u[1]))), .dtype = .physical, .flags = .{ .ability = true }, .style = .bolt_phys });
                    g.emit(.{ .area = .{ .p = d.pt[0], .dir = c.dirTo(prev_p, d.pt[0]).angle(), .radius = 95, .a = &def.abilities[0], .src = e, .variant = 5 - d.u[0] } });
                    d.u[2] = 1;
                } else bounceNext(g, e, d, true);
            }
        }
    }
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr_row| {
        const pr = pr_row.get(.proj);
        if (!pr.src.eql(e) or pr.ability == null or !c.std.mem.eql(u8, pr.ability.?.name, def.abilities[3].name)) continue;
        const p_pos = pr_row.get(.pos);
        const from = p_pos.prev;
        const to = p_pos.p;
        if (to.dist(from) < 1.0) continue;
        var cands: [32]c.Entity = undefined;
        var n_cand: usize = 0;
        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |ur| {
            const tu = ur.get(.unit);
            if (tu.kind.structure() or !g.targetable(ur.e, my_team) or c.kits.realmIsolated(g, e, ur.e)) continue;
            var seen = false;
            for (pr.hits[0..pr.nhits]) |hit_e| seen = seen or hit_e.eql(ur.e);
            if (!seen and c.Vec2.segDist(ur.get(.pos).p, from, to) <= pr.width + tu.radius and n_cand < cands.len) {
                cands[n_cand] = ur.e;
                n_cand += 1;
            }
        }
        var i: usize = 1;
        while (i < n_cand) : (i += 1) {
            var j = i;
            while (j > 0 and c.posOf(g, cands[j]).sub(from).dot(pr.dir) < c.posOf(g, cands[j - 1]).sub(from).dot(pr.dir)) : (j -= 1) c.std.mem.swap(c.Entity, &cands[j], &cands[j - 1]);
        }
        const is_fourth = pr.vfx_variant == 2;
        for (cands[0..n_cand]) |dst| {
            if (pr.nhits < pr.hits.len) {
                pr.hits[pr.nhits] = dst;
                pr.nhits += 1;
            }
            const hp = c.hp(g, dst) orelse continue;
            const tu = c.unit(g, dst) orelse continue;
            g.hit(.{ .src = e, .dst = dst, .amount = pr.dmg * (1.0 + 3.0 * c.std.math.clamp((hp.max - hp.hp) / @max(1.0, hp.max), 0.0, 1.0)), .dtype = .physical, .flags = .{ .ability = true, .crit = is_fourth }, .style = .ult_burst });
            _ = c.applyCc(g, e, dst, .slow, 0.5, 0.80);
            markTarget(g, h, dst);
            if (tu.kind == .hero) {
                g.emit(.{ .area = .{ .p = c.posOf(g, dst), .dir = p_pos.face, .radius = 160, .a = &def.abilities[3], .src = e, .variant = if (is_fourth) 4 else 2 } });
                g.w.kill(pr_row.e);
                break;
            }
        }
    }
    for (0..3) |k| {
        if (d.u[3 + k] == 0) continue;
        const tp = d.pt[1 + k];
        var still = false;
        for (g.fields.list) |f| still = still or (f.kind == .trap and f.left > 0 and f.owner.eql(e) and f.tag == K.e_tag and f.p.dist(tp) < 2.0);
        if (!still) {
            d.u[3 + k] = 0;
            bloomTrap(g, e, h, tp);
        }
    }
    c.tickDown(&d.f[9], c.dt);
    if (d.recast.active()) {
        if (c.mov(g, e)) |m| c.movement.stop(m);
        if (c.recastStep(h, 3)) g.fields.clearSlot(g, e, 3);
    }
}
pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const bonus_as = @max(0.0, s.as_pct);
    const crit = c.std.math.clamp(s.crit, 0.0, 1.0);
    s.attack_speed = 0.625 + 0.019 * @as(f32, @floatFromInt(h.level - 1));
    s.as_pct = 0;
    s.ad += s.ad * (c.effect.levelLerp(h.level, 0.04, 0.44) + 0.35 * crit + 0.25 * bonus_as);
}
pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return if (slot < 2) c.manaLinear(h.rank[slot], def.abilities[slot].mana, 5.0) else if (slot == 3 and c.dynConst(h).recast.active()) 0 else c.slotMana(h, slot);
}
pub fn onAbilityCast(g: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    const d = c.dyn(h);
    d.f[0] = g.time;
    if (d.u[7] > 0 and d.f[11] > 0) d.f[11] = 0;
    if (slot == 1) d.u[6] = 1;
}
pub fn onDeath(g: *c.Game, e: c.Entity, _: *c.comp.Hero) void {
    g.fields.clearSlot(g, e, 3);
}
pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[7] == 1;
}
pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    d.f[0] = g.time;
    if (d.u[7] > 0 and d.f[11] > 0) d.f[11] = 0;
    if (d.u[7] != 0) return .{};
    const tu = c.unit(g, target);
    const hp = c.hp(g, target);
    if (tu == null or tu.?.kind.structure() or hp == null) return .{ .force_crit = true };
    const pct: f32 = if (h.level >= 11) 0.25 else if (h.level >= 6) 0.20 else 0.15;
    var exec_dmg = @max(0.0, hp.?.max - hp.?.hp) * pct;
    if (tu.?.kind.wild()) exec_dmg = @min(exec_dmg, 800.0);
    return .{ .bonus = exec_dmg / @max(1.0, 1.75 + c.st(g, e).?.crit_dmg), .force_crit = true };
}
pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    c.dyn(h).f[0] = g.time;
    if (tu.kind == .hero) markTarget(g, h, dst);
    if (flags.basic and flags.crit) grantCritMs(g, src, h);
}
pub fn onKill(g: *c.Game, killer: c.Entity, kh: *c.comp.Hero, victim: c.Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind == .hero) bloomTrap(g, killer, kh, c.posOf(g, victim));
}
pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    if (c.dynConst(h).recast.active() and slot != 3) return false;
    return if (slot == 0) !pickQEnemy(g, e, c.posOf(g, e), def.abilities[0].range, cursor orelse c.posOf(g, e), .{ .none, .none, .none }, false).isNone() else true;
}
pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    const d = c.dyn(h);
    if (slot != 3 or !d.recast.active()) return false;
    if (d.f[9] > 0) return true;
    d.f[0] = g.time;
    const full_cd = d.recast.full_cd;
    const shot_num = d.recast.advance(10.0);
    if (shot_num == 0) return true;
    d.f[9] = 0.4;
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, cursor);
    const angle = dir.angle();
    if (c.pos(g, e)) |p| p.face = angle;
    const is_fourth = shot_num == 4;
    const base_shot: f32 = 64.0 * @as(f32, @floatFromInt(@max(1, h.rank[3]))) + 0.25 * c.st(g, e).?.ad;
    const ab = &def.abilities[3];
    _ = c.spawnLinear(g, e, cursor, ab, if (is_fourth) base_shot * 2.0 else base_shot, .{ .start = pos, .dir = dir, .speed = 4600, .range = K.r_len, .width = 75, .dtype = .physical, .flags = .{ .ability = true, .crit = is_fourth }, .color = c.style.moon, .no_collide = true, .vfx_variant = if (is_fourth) 2 else 1 });
    g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = 90, .a = ab, .src = e, .variant = if (is_fourth) 3 else 1 } });
    g.emit(.{ .shot = .{ .src = e, .p = pos, .dir = angle } });
    if (!d.recast.active()) {
        h.cd[3] = full_cd;
        h.cd_max[3] = full_cd;
        g.fields.clearSlot(g, e, 3);
    }
    return true;
}
pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const my_team = c.teamOf(ctx.g, ctx.e);
    const rank = @max(1, ctx.spell.rank);
    switch (ctx.slot) {
        0 => {
            const target = pickQEnemy(ctx.g, ctx.e, pos, def.abilities[0].range, ctx.cursor, .{ .none, .none, .none }, false);
            if (target.isNone()) return;
            const rf: f32 = @floatFromInt(rank - 1);
            const tp = c.posOf(ctx.g, target);
            const travel = c.std.math.clamp(pos.dist(tp) / 2100.0, 0.12, 0.22);
            d.u[0..3].* = .{ 4, 0, 0 };
            d.ent = .{ target, .none, .none, .none };
            d.pt[0] = pos;
            d.f[6..8].* = .{ travel, 44.0 + 25.0 * rf + (0.44 + 0.075 * rf) * ctx.stats.ad + 0.60 * ctx.stats.ap };
            spawnQArcProj(ctx.g, ctx.e, pos, tp, travel, 1);
        },
        1 => {
            const angle = c.dirTo(pos, ctx.cursor).angle();
            const root_dur = 1.25 + 0.25 * @as(f32, @floatFromInt(rank - 1));
            var rooted_any = false;
            for (c.effect.queryRect(ctx.g, ctx.e, my_team, pos, angle, K.w_len, K.w_w, .{}).slice()) |dst| {
                if (c.kits.realmIsolated(ctx.g, ctx.e, dst)) continue;
                const tu = c.unit(ctx.g, dst) orelse continue;
                const is_minion = tu.kind == .melee or tu.kind == .ranged or tu.kind == .siege;
                if (tu.kind == .hero and isMarked(ctx.g, ctx.h, my_team, dst)) {
                    _ = c.applyCc(ctx.g, ctx.e, dst, .root, root_dur, 1.0);
                    const dh = c.hero(ctx.g, dst);
                    if (dh != null and dh.?.slot < c.game.team_size) ctx.h.kit.dyn.f[1 + dh.?.slot] = 0;
                    rooted_any = true;
                }
                ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = if (is_minion) ctx.dmg * 0.75 else ctx.dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_control });
            }
            if (rooted_any) grantCritMs(ctx.g, ctx.e, ctx.h);
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = K.w_len, .a = &def.abilities[1], .src = ctx.e } });
        },
        2 => {
            const spot = ctx.g.nav.snap(pos.add(c.dirTo(pos, ctx.cursor).mul(@min(pos.dist(ctx.cursor), ctx.spell.def.range))));
            const throw_dist = pos.dist(spot);
            if (throw_dist > 30.0) _ = c.spawnLinear(ctx.g, ctx.e, spot, &def.abilities[2], 0, .{ .start = pos, .dir = c.dirTo(pos, spot), .speed = throw_dist / 0.22, .range = throw_dist, .width = 24, .color = c.style.moon, .blockable = false, .reflectable = false, .no_collide = true, .arc_h = 0.90 });
            _ = c.spawnTrap(ctx.g, ctx.e, spot, 160, .{ .arm_t = 1.0, .dur = 180.0, .cc = .slow, .cc_dur = 2.0, .cc_amt = 0.35, .tag = K.e_tag, .slot = 2 });
            for (0..3) |k| if (d.u[3 + k] == 0) {
                d.u[3 + k] = 1;
                d.pt[1 + k] = spot;
                return;
            };
            d.u[3] = 1;
            d.pt[1] = spot;
        },
        3 => {
            const full_cd = ctx.spell.def.cooldown(rank, ctx.stats);
            const aim_ang = c.dirTo(pos, ctx.cursor).angle();
            d.recast.arm(full_cd, 10.0, 5);
            d.f[8..10].* = .{ aim_ang, 0 };
            ctx.h.cd[3] = 0;
            ctx.h.cd_max[3] = full_cd;
            if (c.mov(ctx.g, ctx.e)) |m| c.movement.stop(m);
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            for ([_]f32{ aim_ang - 0.52, aim_ang + 0.52 }) |edge_ang| if (c.spawnZone(ctx.g, ctx.e, pos, 20, 10.0, .{ .dtype = .physical, .slot = 3 })) |fld| {
                fld.shape = .segment;
                fld.p2 = pos.add(c.Vec2.fromAngle(edge_ang).mul(K.r_len));
                fld.half_width = 16;
            };
        },
        else => {},
    }
}
pub fn onMoveOrder(g: *c.Game, e: c.Entity, _: c.Vec2) bool {
    return if (c.hero(g, e)) |h| c.dynConst(h).recast.active() else false;
}
pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const d = c.dynConst(ctx.h);
    if (d.recast.active()) return if (ctx.slot == 3 and d.f[9] <= 0) c.aiLead(ctx, K.r_len, 0.1) else false;
    return switch (ctx.slot) {
        3 => if (ctx.dist > ctx.st.range + 150 and ctx.dist <= 3200 and ctx.ehp.hp < ctx.ehp.max * 0.7) ctx.cast(ctx.tp) else false,
        1 => if (isMarked(ctx.g, ctx.h, c.teamOf(ctx.g, ctx.e), c.nearestHero(ctx.g, ctx.e, ctx.tp, 120)) or ctx.dist > ctx.st.range + 100) c.aiLead(ctx, 2400, 0.25) else false,
        else => c.standardAiCombo(ctx),
    };
}
const expect = c.std.testing.expect;
fn step(r: *c.Rig, s: u8, at: c.Vec2, sec: f32) f32 {
    const pre = r.foeHp(r.foe);
    r.cast(s, at);
    r.run(sec);
    return pre - r.foeHp(r.foe);
}
fn railCount(g: *c.Game, owner: c.Entity) usize {
    var n: usize = 0;
    for (g.fields.list) |f| n += @intFromBool(f.kind != .none and f.owner.eql(owner) and f.slot == 3);
    return n;
}
test "jhin P Q W E R" {
    var r = try c.Rig.init(.jhin);
    defer r.deinit();
    r.maxFoe();
    r.meAt(6400, 7000);
    r.foeAt(6700, 7000);
    const ad_before = c.st(r.g, r.me).?.ad;
    r.g.giveGold(r.me, 5000, null);
    r.g.command(r.me, .{ .buy = .berserkers });
    r.tick();
    try expect(c.st(r.g, r.me).?.as_pct == 0 and c.st(r.g, r.me).?.ad > ad_before);
    const foe_hp = c.hp(r.g, r.foe).?;
    foe_hp.hp = foe_hp.max * 0.5;
    const hp_before = foe_hp.hp;
    const h = c.hero(r.g, r.me).?;
    h.kit.dyn.u[7] = 1;
    try expect(empoweredAttack(r.g, r.me, h));
    c.combat.launch(r.g, r.me, r.foe);
    r.run(0.5);
    try expect(foe_hp.hp < hp_before and r.hasBuff(r.me, .ms));
    r.run(2.1);
    r.foeAt(6800, 7000);
    foe_hp.hp = foe_hp.max;
    try expect(step(&r, 0, r.foePos(), 0.5) > 0);
    _ = step(&r, 1, r.foePos(), 0.1);
    try expect(r.hasFx(.telegraph_rect));
    r.run(0.9);
    try expect(r.hasBuff(r.foe, .root));
    _ = step(&r, 2, r.foePos(), 1.2);
    const hp_before_bloom = foe_hp.hp;
    r.run(2.3);
    try expect(foe_hp.hp < hp_before_bloom);
    _ = step(&r, 3, r.foePos(), 0.4);
    try expect(railCount(r.g, r.me) == 2);
    for (0..4) |_| try expect(step(&r, 3, r.foePos(), 0.5) > 0);
    try expect(!h.kit.dyn.recast.active() and railCount(r.g, r.me) == 0);
}
