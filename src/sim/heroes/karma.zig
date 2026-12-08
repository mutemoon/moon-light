const c = @import("common.zig");
const style = @import("../../style.zig");

const q_mana = [5]f32{ 40, 50, 60, 70, 80 };
const q_dmg = [5]f32{ 60, 110, 160, 210, 260 };
const rq_bonus = [4]f32{ 40, 100, 160, 220 };
const rq_burst = [4]f32{ 40, 130, 220, 310 };

const w_mana = [5]f32{ 50, 55, 60, 65, 70 };
const w_half_dmg = [5]f32{ 40, 65, 90, 115, 140 };
const w_root_dur = [5]f32{ 1.6, 1.7, 1.8, 1.9, 2.0 };
const rw_bonus_root = [4]f32{ 0.0, 0.75, 1.0, 1.25 };

const e_mana = [5]f32{ 60, 65, 70, 75, 80 };
const e_shield = [5]f32{ 80, 130, 180, 230, 280 };
const re_shield = [4]f32{ 45, 85, 125, 165 };

const tag_rq_field: u8 = 82;
const tag_w_tether: u8 = 83;
const tag_w_mark: f32 = 83.0;

const rq_proj_size: f32 = 57.0;
const rq_field_sentinel: f32 = 2.0;
const rq_field_dur: f32 = 1.5;

const w_tether_sentinel: f32 = 2.05;
const w_tether_dur: f32 = 2.0;
const w_tether_break: f32 = 825.0;
const w_range: f32 = 675.0;

const q_range: f32 = 950.0;
const q_radius: f32 = 280.0;
const q_speed: f32 = 1700.0;
const q_half_width: f32 = 60.0;
const rq_half_width: f32 = 80.0;

const e_range: f32 = 800.0;
const e_spread_radius: f32 = 700.0;
const e_dur: f32 = 2.0;

const mantra_dur: f32 = 8.0;
const passive_refund: f32 = 4.0;

pub const def: c.data.HeroDef = .{
    .name = "Karma",
    .title = "扇子妈",
    .role = "法师 / 辅助",
    .lore = "灵魂之火在双扇间流转，既能以光焰灼击来敌，亦能化作庇佑全军的疾风之盾。",
    .passive = .{ "聚集之火", "技能伤害命中敌方英雄时，减少灵魂(R)当前冷却4秒。" },
    .base = .{
        .hp = 604,
        .mp = 374,
        .hp_regen = 1.1,
        .mp_regen = 2.6,
        .ad = 51,
        .armor = 28,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 525,
    },
    .per = .{
        .hp = 109,
        .mp = 40,
        .hp_regen = 0.11,
        .mp_regen = 0.16,
        .ad = 3.3,
        .armor = 5.0,
        .mr = 1.3,
        .as_pct = 0.023,
    },
    .projectile_speed = 1200,
    .visual_base = .glint,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rylais, .rabadons, .void_staff },
    .abilities = .{
        .{
            .name = "内心之火",
            .desc = "发射在首个命中敌人处爆炸的能量球，造成魔法伤害并减速40%；灵魂强化发射在最大距离也会引爆并留下二段爆发领域。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 9,
            .cd_per = 1.0,
            .mana = 40,
            .dmg = 60,
            .dmg_per = 50,
            .ap = 0.70,
            .dtype = .magic,
            .range = q_range,
            .radius = q_half_width,
            .speed = q_speed,
            .explode = q_radius,
            .windup = 0.25,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 1.5,
        },
        .{
            .name = "专注",
            .desc = "连接目标造成魔法伤害并显形，2秒未断开则再次造成伤害并禁锢；灵魂强化提供两段已损生命治疗并延长禁锢。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 12,
            .mana = 50,
            .dmg = 40,
            .dmg_per = 25,
            .ap = 0.45,
            .dtype = .magic,
            .range = w_range,
            .radius = w_tether_break,
            .windup = 0.25,
            .recover = 0.05,
            .cc = .root,
            .cc_dur = 1.6,
        },
        .{
            .name = "鼓舞",
            .desc = "为自己或友方英雄提供2秒护盾与40%移速；灵魂强化增加护盾并向周围友军扩散护盾与15%移速。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 10,
            .cd_per = 0.5,
            .mana = 60,
            .range = e_range,
            .shield = 80,
            .shield_per = 50,
            .ms_pct = 0.40,
            .buff_dur = e_dur,
        },
        .{
            .name = "灵魂",
            .desc = "强化8秒内的下一个基础技能（游戏开始即拥有1级）；可在受控制期间施放。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 40,
            .cd_per = 2.0,
            .mana = 0,
            .buff_dur = mantra_dur,
        },
    },
};

fn mantraRank(h: *const c.comp.Hero) u8 {
    return c.std.math.clamp(@max(@as(u8, 1), h.rank[3]), 1, 4);
}

fn isMantraActive(g: *const c.Game, e: c.Entity) bool {
    const b = g.w.get(e, .buffs) orelse return false;
    return b.has(.empower);
}

fn consumeMantra(g: *c.Game, e: c.Entity, h: *const c.comp.Hero) ?u8 {
    const b = g.w.get(e, .buffs) orelse return null;
    if (!b.has(.empower)) return null;
    b.remove(.empower);
    return mantraRank(h);
}

fn renewalHeal(g: *c.Game, e: c.Entity, ap: f32) void {
    const hp = g.w.get(e, .health) orelse return;
    const missing = @max(0.0, hp.max - hp.hp);
    const pct = 0.17 + 0.01 * (ap / 100.0);
    _ = c.effect.healUnit(g, e, e, missing * pct);
}

fn applyKarmaShield(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    c.effect.shieldUnit(g, dst, amount, dur);
    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*bx| {
        if (bx.kind == .shield and bx.src.isNone() and bx.time > 0 and bx.value > 0) {
            bx.src = src;
        }
    }
}

fn findWTarget(g: *c.Game, e: c.Entity, cursor: ?c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    const aim_p = cursor orelse my_pos;
    var best_hero: c.Entity = .none;
    var best_hero_cur: f32 = c.std.math.floatMax(f32);
    var best_other: c.Entity = .none;
    var best_other_cur: f32 = c.std.math.floatMax(f32);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) - u.radius > w_range) continue;
        const cur_d = p.dist(aim_p);
        if (u.kind == .hero) {
            if (cur_d < best_hero_cur) {
                best_hero_cur = cur_d;
                best_hero = r.e;
            }
        } else if (cur_d < best_other_cur) {
            best_other_cur = cur_d;
            best_other = r.e;
        }
    }
    if (!best_hero.isNone() and (cursor == null or best_hero_cur <= 220 or best_other.isNone() or best_hero_cur <= best_other_cur + 80)) {
        return best_hero;
    }
    return best_other;
}

fn findAllyHeroNear(g: *c.Game, e: c.Entity, cursor: c.Vec2) c.Entity {
    const team = c.teamOf(g, e);
    const my_pos = c.posOf(g, e);
    var best: c.Entity = e;
    var best_cur: f32 = my_pos.dist(cursor);

    for (g.heroes[team]) |ally| {
        const u = g.aliveUnit(ally) orelse continue;
        if (!ally.eql(e) and c.kits.realmIsolated(g, e, ally)) continue;
        const p = c.posOf(g, ally);
        if (p.dist(my_pos) - u.radius > e_range) continue;
        const cur_d = p.dist(cursor);
        if (cur_d < best_cur) {
            best_cur = cur_d;
            best = ally;
        }
    }
    return best;
}

fn spawnSoulflareZone(g: *c.Game, owner: c.Entity, team: u8, center: c.Vec2, burst_dmg: f32) void {
    if (g.fields.spawnGroundZone(owner, team, center, q_radius, rq_field_sentinel, 0, 0, .magic)) |idx| {
        g.fields.list[idx].tag = tag_rq_field;
        g.fields.list[idx].slot = 0;
        g.fields.list[idx].heal = burst_dmg;
    }
    g.fx(center, .{ .kind = .telegraph_ring, .dur = rq_field_dur, .radius = q_radius, .team = team, .color = style.vfx_pal.spectral });
}

fn tickSoulflareProjectiles(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.kit.dyn.u[0] == 0) return;

    var found_pos: ?c.Vec2 = null;
    var near_end = false;
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (p.src.eql(e) and p.size == rq_proj_size) {
            found_pos = pr.get(.pos).p;
            near_end = p.left <= p.speed * c.dt * 1.1;
            break;
        }
    }

    if (found_pos) |fp| {
        h.kit.dyn.pt[0] = fp;
        if (near_end) h.kit.dyn.u[1] = 1;
        return;
    }

    // Projectile finished this tick (hit enemy or reached max range)
    h.kit.dyn.u[0] = 0;
    const reached_end = h.kit.dyn.u[1] != 0;
    h.kit.dyn.u[1] = 0;

    const team = c.teamOf(g, e);
    var explode_p = if (reached_end) h.kit.dyn.pt[1] else h.kit.dyn.pt[0];
    const hits = c.effect.queryCircle(g, e, team, explode_p, q_radius + 100.0, .{});
    var any_hit_this_tick = false;
    var best_hit_d: f32 = c.std.math.floatMax(f32);
    for (hits.slice()) |dst| {
        if (g.w.get(dst, .health)) |hp| {
            if (hp.last_hit >= g.time - c.dt * 1.5) {
                any_hit_this_tick = true;
                const dp = c.posOf(g, dst);
                const d = dp.dist(explode_p);
                if (d < best_hit_d) {
                    best_hit_d = d;
                    explode_p = dp;
                }
            }
        }
    }
    if (reached_end and !any_hit_this_tick) {
        _ = c.circleHit(g, e, explode_p, q_radius, &def.abilities[0], h.kit.dyn.f[0], .slow, 1.5, 0.40, .{});
        g.emit(.{ .area = .{ .p = explode_p, .dir = h.kit.dyn.f[2], .radius = q_radius, .a = &def.abilities[0], .src = e, .variant = 0 } });
        g.emit(.{ .area = .{ .p = explode_p, .dir = h.kit.dyn.f[2], .radius = q_radius, .a = &def.abilities[0], .src = e, .variant = 1 } });
        spawnSoulflareZone(g, e, team, explode_p, h.kit.dyn.f[1]);
    } else if (any_hit_this_tick or reached_end) {
        g.emit(.{ .area = .{ .p = explode_p, .dir = h.kit.dyn.f[2], .radius = q_radius, .a = &def.abilities[0], .src = e, .variant = 1 } });
        spawnSoulflareZone(g, e, team, explode_p, h.kit.dyn.f[1]);
    }
}

fn tickSoulflareZones(g: *c.Game, e: c.Entity) void {
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.tag != tag_rq_field or !f.owner.eql(e)) continue;
        const elapsed = rq_field_sentinel - f.left;
        if (elapsed >= rq_field_dur) {
            _ = c.circleHit(g, e, f.p, q_radius, &def.abilities[0], f.heal, .none, 0, 0, .{});
            g.emit(.{ .area = .{ .p = f.p, .dir = 0, .radius = q_radius, .a = &def.abilities[0], .src = e, .variant = 2 } });
            f.* = .{};
            continue;
        }
        const targets = c.effect.queryCircle(g, e, f.team, f.p, q_radius, .{});
        for (targets.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.25, 0.50);
        }
    }
}

fn updateWMark(g: *c.Game, owner: c.Entity, target: c.Entity, new_time: ?f32) void {
    const b = g.w.get(target, .buffs) orelse return;
    var changed = false;
    for (&b.list) |*bx| {
        if (bx.kind == .stats and bx.src.eql(owner) and @abs(bx.dur - tag_w_mark) < 0.01) {
            if (new_time) |nt| {
                bx.time = nt;
            } else {
                bx.* = .{};
                changed = true;
            }
        }
    }
    if (changed) b.settle();
}

fn tickWTethers(g: *c.Game, e: c.Entity, ap: f32) void {
    const my_pos = c.posOf(g, e);
    for (&g.fields.list) |*f| {
        if (f.kind != .tether or f.tag != tag_w_tether or !f.owner.eql(e)) continue;
        const tu = g.aliveUnit(f.target) orelse {
            if (f.hp_ticks > 0) renewalHeal(g, e, ap);
            updateWMark(g, e, f.target, null);
            f.* = .{};
            continue;
        };
        if (c.kits.realmIsolated(g, e, f.target)) {
            updateWMark(g, e, f.target, null);
            f.* = .{};
            continue;
        }
        const tpos = c.posOf(g, f.target);
        if (tpos.dist(my_pos) > w_tether_break) {
            updateWMark(g, e, f.target, null);
            f.* = .{};
            continue;
        }
        tu.reveal = @max(tu.reveal, 0.25);

        const elapsed = w_tether_sentinel - f.left;
        if (elapsed >= w_tether_dur) {
            g.hit(.{
                .src = e,
                .dst = f.target,
                .amount = f.heal,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .style = def.abilities[1].style,
            });
            const bonus_root = if (f.hp_ticks > 0) rw_bonus_root[c.rankIdx(f.hp_ticks, 4)] else 0.0;
            const root_t = f.cc_dur + bonus_root;
            if (c.effect.applyCc(g, e, f.target, .root, root_t, 0)) {
                tu.reveal = @max(tu.reveal, root_t);
            }
            updateWMark(g, e, f.target, root_t);
            if (f.hp_ticks > 0) renewalHeal(g, e, ap);
            g.emit(.{ .area = .{ .p = tpos, .dir = tpos.sub(my_pos).angle(), .radius = 120, .a = &def.abilities[1], .src = e } });
            f.* = .{};
        }
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.rank[3] == 0) h.rank[3] = 1;
    const u = g.w.get(e, .unit) orelse return;
    if (!u.alive) return;

    const ap = if (g.w.get(e, .stats)) |st| st.ap else 0.0;
    tickSoulflareProjectiles(g, e, h);
    tickSoulflareZones(g, e);
    tickWTethers(g, e, ap);
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => q_mana[c.rankIdx(h.rank[0], 5)],
        1 => w_mana[c.rankIdx(h.rank[1], 5)],
        2 => e_mana[c.rankIdx(h.rank[2], 5)],
        3 => 0,
        else => 0,
    };
}

pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    _ = h;
    return switch (slot) {
        1 => !findWTarget(g, e, cursor).isNone(),
        3 => !isMantraActive(g, e),
        else => true,
    };
}

pub fn onDamageDealt(g: *c.Game, src: c.Entity, dst: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = g;
    _ = src;
    _ = dst;
    if (flags.ability and !flags.proc and tu.kind == .hero and dealt > 0) {
        h.cd[3] = @max(0.0, h.cd[3] - passive_refund);
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const team = c.teamOf(ctx.g, ctx.e);
    const my_pos = c.posOf(ctx.g, ctx.e);
    const my_rad = if (ctx.g.w.get(ctx.e, .unit)) |u| u.radius else 0;

    switch (ctx.slot) {
        0 => {
            const qr = c.rankIdx(ctx.spell.rank, 5);
            const dir = c.dirTo(my_pos, ctx.cursor);
            const start = my_pos.add(dir.mul(my_rad));
            const base_dmg = q_dmg[qr] + 0.70 * ctx.stats.ap;

            if (consumeMantra(ctx.g, ctx.e, ctx.h)) |mr| {
                const mi = c.rankIdx(mr, 4);
                const init_dmg = base_dmg + rq_bonus[mi] + 0.30 * ctx.stats.ap;
                const burst_dmg = rq_burst[mi] + 0.50 * ctx.stats.ap;
                _ = c.projectile.spawnLinear(ctx.g, .{
                    .src = ctx.e,
                    .team = team,
                    .start = start,
                    .dir = dir,
                    .speed = q_speed,
                    .range = q_range,
                    .width = rq_half_width,
                    .dmg = init_dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .explode = q_radius,
                    .ability = &def.abilities[0],
                    .size = rq_proj_size,
                    .vfx_variant = 1,
                });
                ctx.h.kit.dyn.u[0] = 1;
                ctx.h.kit.dyn.u[1] = 0;
                ctx.h.kit.dyn.pt[0] = start;
                ctx.h.kit.dyn.pt[1] = start.add(dir.mul(q_range));
                ctx.h.kit.dyn.f[0] = init_dmg;
                ctx.h.kit.dyn.f[1] = burst_dmg;
                ctx.h.kit.dyn.f[2] = dir.angle();
            } else {
                _ = c.projectile.spawnLinear(ctx.g, .{
                    .src = ctx.e,
                    .team = team,
                    .start = start,
                    .dir = dir,
                    .speed = q_speed,
                    .range = q_range,
                    .width = q_half_width,
                    .dmg = base_dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .explode = q_radius,
                    .ability = &def.abilities[0],
                    .size = 40.0,
                });
            }
        },
        1 => {
            const tgt = findWTarget(ctx.g, ctx.e, ctx.cursor);
            if (tgt.isNone()) return;
            const wr = c.rankIdx(ctx.spell.rank, 5);
            const half_dmg = w_half_dmg[wr] + 0.45 * ctx.stats.ap;
            ctx.g.hit(.{
                .src = ctx.e,
                .dst = tgt,
                .amount = half_dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .style = ctx.spell.def.style,
            });
            if (ctx.g.w.get(tgt, .unit)) |tu| tu.reveal = @max(tu.reveal, 0.25);
            if (ctx.g.w.get(tgt, .buffs)) |tb| {
                tb.add(.{ .kind = .stats, .value = 2.0, .time = w_tether_dur + 0.15, .dur = tag_w_mark, .src = ctx.e });
            }

            var m_rank: u8 = 0;
            if (consumeMantra(ctx.g, ctx.e, ctx.h)) |mr| {
                m_rank = mr;
                renewalHeal(ctx.g, ctx.e, ctx.stats.ap);
            }

            if (ctx.g.fields.spawnTether(ctx.e, tgt, team, my_pos, w_tether_break, w_tether_sentinel, 0, .magic)) |idx| {
                ctx.g.fields.list[idx].follow_owner = true;
                ctx.g.fields.list[idx].dur = w_tether_dur;
                ctx.g.fields.list[idx].resolve_pull = false;
                ctx.g.fields.list[idx].slot = ctx.slot;
                ctx.g.fields.list[idx].tag = tag_w_tether;
                ctx.g.fields.list[idx].cc_dur = w_root_dur[wr];
                ctx.g.fields.list[idx].heal = half_dmg;
                ctx.g.fields.list[idx].hp_ticks = m_rank;
            }
        },
        2 => {
            const tgt = findAllyHeroNear(ctx.g, ctx.e, ctx.cursor);
            const er = c.rankIdx(ctx.spell.rank, 5);
            const base_shield = e_shield[er] + 0.60 * ctx.stats.ap;
            const tgt_pos = c.posOf(ctx.g, tgt);

            if (consumeMantra(ctx.g, ctx.e, ctx.h)) |mr| {
                const extra = re_shield[c.rankIdx(mr, 4)] + 0.45 * ctx.stats.ap;
                applyKarmaShield(ctx.g, ctx.e, tgt, base_shield + extra, e_dur);
                if (ctx.g.w.get(tgt, .buffs)) |tb| {
                    tb.add(.{ .kind = .ms, .value = 0.40, .time = e_dur, .src = ctx.e });
                }
                ctx.g.emit(.{ .area = .{ .p = tgt_pos, .dir = tgt_pos.sub(my_pos).angle(), .radius = 140, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
                for (ctx.g.heroes[team]) |ally| {
                    if (ally.eql(tgt)) continue;
                    const au = ctx.g.aliveUnit(ally) orelse continue;
                    if (!ally.eql(ctx.e) and c.kits.realmIsolated(ctx.g, ctx.e, ally)) continue;
                    const ap = c.posOf(ctx.g, ally);
                    if (ap.dist(tgt_pos) - au.radius <= e_spread_radius) {
                        applyKarmaShield(ctx.g, ctx.e, ally, extra, e_dur);
                        if (ctx.g.w.get(ally, .buffs)) |ab| {
                            ab.add(.{ .kind = .ms, .value = 0.15, .time = e_dur, .src = ctx.e });
                        }
                        ctx.g.emit(.{ .area = .{ .p = ap, .dir = ap.sub(tgt_pos).angle(), .radius = 140, .a = ctx.spell.def, .src = ctx.e, .variant = 2 } });
                    }
                }
                ctx.g.fx(tgt_pos, .{ .kind = .ring, .dur = 0.35, .radius = e_spread_radius, .color = style.vfx_pal.spectral });
            } else {
                applyKarmaShield(ctx.g, ctx.e, tgt, base_shield, e_dur);
                if (ctx.g.w.get(tgt, .buffs)) |tb| {
                    tb.add(.{ .kind = .ms, .value = 0.40, .time = e_dur, .src = ctx.e });
                }
                ctx.g.emit(.{ .area = .{ .p = tgt_pos, .dir = tgt_pos.sub(my_pos).angle(), .radius = 140, .a = ctx.spell.def, .src = ctx.e } });
            }
        },
        3 => {
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                b.add(.{ .kind = .empower, .value = 1.0, .time = mantra_dur, .src = ctx.e });
            }
            const face = if (ctx.g.w.get(ctx.e, .pos)) |ps| ps.face else 0;
            ctx.g.emit(.{ .area = .{ .p = my_pos, .dir = face, .radius = 140, .a = ctx.spell.def, .src = ctx.e } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *c.data.Stats, p: c.Vec2, slot: u8, a: *const c.data.Ability, tp: c.Vec2, vel: c.Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = h;
    _ = st;
    _ = a;
    _ = ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (!isMantraActive(g, e) and (dist <= 900 or my_hp.hp < my_hp.max * 0.65)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        0 => if (dist <= 900) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        1 => if (dist <= w_range) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (dist <= 750 and (my_hp.hp < my_hp.max * 0.85 or isMantraActive(g, e) or dist < 500)) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

test "karma starts with rank 1 mantra and passive reduces r cooldown on q hit" {
    const g = try c.testDuel(.karma);
    defer g.destroy();
    const player = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(player, .hero).?.mp = g.w.get(player, .stats).?.mp;

    // Fresh Karma begins with Mantra available even before leveling R
    const h = g.w.get(player, .hero).?;
    try c.std.testing.expect(mantraRank(h) >= 1);

    g.teleport(player, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6800, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.command(player, .{ .stop = {} });
    // Cast R then Q (Soulflare): R goes on CD, Q + Soulflare field deal two hits reducing R CD
    g.command(player, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    const r_cd_start = h.cd[3];
    try c.std.testing.expect(r_cd_start > 25.0);

    const hp_before = g.w.get(foe, .health).?.hp;
    g.command(player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6800, .y = 7000 } } });
    c.runSim(g, 0.8);
    const hp_after_init = g.w.get(foe, .health).?.hp;
    try c.std.testing.expect(hp_after_init < hp_before);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));

    var saw_rq_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == tag_rq_field and f.slot == 0 and f.owner.eql(player)) {
            saw_rq_field = true;
            break;
        }
    }
    try c.std.testing.expect(saw_rq_field);

    var saw_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |r| if (r.get(.fx).kind == .telegraph_ring) {
        saw_telegraph = true;
    };
    try c.std.testing.expect(saw_telegraph);

    // Wait past 1.5s Soulflare field detonation
    c.runSim(g, 1.6);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_after_init);
    try c.std.testing.expect(h.cd[3] < r_cd_start - 7.0);
}

test "karma w tethers, roots after 2s, and mantra renewal heals twice" {
    const g = try c.testDuel(.karma);
    defer g.destroy();
    const player = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(player, .hero).?.mp = g.w.get(player, .stats).?.mp;

    g.teleport(player, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.command(player, .{ .stop = {} });
    const php = g.w.get(player, .health).?;
    php.hp = php.max * 0.4;
    const hp_start = php.hp;

    g.command(player, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    g.command(player, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.4);
    const hp_after_first_heal = g.w.get(player, .health).?.hp;
    try c.std.testing.expect(hp_after_first_heal > hp_start + 50);

    var saw_w_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.tag == tag_w_tether and f.slot == 1 and f.owner.eql(player)) {
            saw_w_tether = true;
            break;
        }
    }
    try c.std.testing.expect(saw_w_tether);

    var saw_w_mark = false;
    for (g.w.get(foe, .buffs).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(player) and @abs(bx.dur - tag_w_mark) < 0.01 and @abs(bx.value - 2.0) < 0.02) {
            saw_w_mark = true;
            break;
        }
    }
    try c.std.testing.expect(saw_w_mark);

    // Wait past 2.0s tether completion
    c.runSim(g, 2.0);
    try c.std.testing.expect(g.w.get(player, .health).?.hp > hp_after_first_heal + 50);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.root));
}

test "karma e and mantra defiance shield and speed nearby allies" {
    const g = try c.testDuel(.karma);
    defer g.destroy();
    const player = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(player, .hero).?.mp = g.w.get(player, .stats).?.mp;

    g.teleport(player, .{ .x = 6400, .y = 7000 });
    g.teleport(ally, .{ .x = 6700, .y = 7000 });
    g.teleport(foe, .{ .x = 7600, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.command(player, .{ .stop = {} });
    g.command(player, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    g.command(player, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);

    try c.std.testing.expect(g.w.get(player, .health).?.shield > 300);
    try c.std.testing.expect(g.w.get(player, .buffs).?.has(.ms));
    try c.std.testing.expect(g.w.get(ally, .health).?.shield > 100);
    try c.std.testing.expect(g.w.get(ally, .buffs).?.has(.ms));

    var ally_has_karma_src = false;
    for (g.w.get(ally, .buffs).?.list) |bx| {
        if (bx.kind == .shield and bx.src.eql(player)) {
            ally_has_karma_src = true;
            break;
        }
    }
    try c.std.testing.expect(ally_has_karma_src);
}
