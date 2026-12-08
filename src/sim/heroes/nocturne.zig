//! Nocturne (梦魇) — melee physical assassin/fighter with Umbra Blades, Duskbringer, Shroud of Darkness, Unspeakable Horror, and Paranoia.
const c = @import("common.zig");
const style = @import("../../style.zig");

const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const p_cooldown: f32 = 12.0;
const p_aoe_radius: f32 = 250;
const p_ad_ratio: f32 = 1.20;
const p_bonus_ratio: f32 = 0.20;
const p_heal_min: f32 = 13.0;
const p_heal_max: f32 = 32.0;
const p_heal_ap: f32 = 0.30;

const q_speed: f32 = 1600;
const q_width: f32 = 80;
const q_trail_width: f32 = 165;
const q_trail_dur: f32 = 5.0;
const q_ms_by_rank = [5]f32{ 0.20, 0.25, 0.30, 0.35, 0.40 };
const q_ad_by_rank = [5]f32{ 15, 25, 35, 45, 55 };
const qe_mana_by_rank = [5]f32{ 60, 65, 70, 75, 80 };

const w_as_by_rank = [5]f32{ 0.30, 0.35, 0.40, 0.45, 0.50 };
const w_shield_dur: f32 = 1.5;
const w_buff_dur: f32 = 5.0;
const q_mark_val: f32 = 777.0;

const e_tether_dur: f32 = 2.0;
const e_break_range: f32 = 465;
const e_fear_by_rank = [5]f32{ 1.25, 1.50, 1.75, 2.00, 2.25 };

const r_range_by_rank = [3]f32{ 2500, 3250, 4000 };
const r_dmg_by_rank = [3]f32{ 150, 275, 400 };
const r_nearsight_dur: f32 = 6.0;
const r_dash_speed: f32 = 2000;

// DynState layout:
// f[0] = P Umbra Blades cooldown
// f[1] = Q Dusk Trail remaining duration
// f[2] = W spell shield remaining duration
// f[3] = W doubled AS buff remaining duration
// f[4] = E tether remaining duration
// f[5] = E tick accumulator
// f[6] = E cached total magic damage
// f[7] = R Paranoia darkness remaining duration
// f[8] = R2 homing dash timeout
// u[0] = Q rank snapshot
// u[1] = 1 while standing on Q Dusk Trail
// u[2] = W rank snapshot
// u[3] = E rank snapshot
// u[4] = R rank snapshot
// u[5] = E ticks dealt (0..4)
// u[6] = Q windup telegraph guard
// u[7] = Q marked enemy breadcrumb segment count (0..5)
// ent[0] = Q marked enemy hero
// ent[1] = E tethered enemy
// ent[2] = R2 dash target
// ent[3] = Q active projectile (for unrolling Dusk Trail field)
// pt[0] = Q trail start
// pt[1] = Q trail end
// pt[2] = Q marked enemy last breadcrumb pos

pub const def: c.data.HeroDef = .{
    .name = "梦魇",
    .title = "永恒梦魇",
    .role = "刺客 / 战士",
    .lore = "从所有生灵噩梦中凝结而成的暗影猎手，在黑暗降临之际瞬间突袭猎物。",
    .passive = .{ "夜魔翅膀", "每隔12秒下次普攻顺劈周围造成120%攻击力伤害，并按命中目标数回复生命。" },
    .base = .{
        .hp = 655,
        .mp = 275,
        .hp_regen = 7.0,
        .mp_regen = 7.0,
        .ad = 62,
        .armor = 38,
        .mr = 32,
        .attack_speed = 0.721,
        .ms = 345,
        .range = 125,
    },
    .per = .{
        .hp = 109,
        .mp = 35,
        .hp_regen = 0.75,
        .mp_regen = 0.45,
        .ad = 2.6,
        .armor = 4.7,
        .mr = 2.05,
        .as_pct = 0.027,
    },
    .projectile_speed = 0,
    .visual_base = .soot,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .berserkers, .stridebreaker, .eclipse, .deaths_dance, .black_cleaver, .steraks_gage },
    .abilities = .{
        .{
            .name = "暗影之刃",
            .desc = "投出暗影之刃造成65/110/155/200/245(+85%额外攻击)物理伤害，留下暗影之径提供20-40%移速和15-55攻击力。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 8,
            .mana = 60,
            .dmg = 65,
            .dmg_per = 45,
            .dtype = .physical,
            .range = 1200,
            .radius = q_width,
            .speed = q_speed,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "黑暗庇护",
            .desc = "被动提升30/35/40/45/50%攻速；主动开启1.5秒法术护盾，成功抵挡技能后攻速翻倍5秒。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 20,
            .cd_per = 2,
            .mana = 50,
            .range = 0,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "无法言喻的恐惧",
            .desc = "用梦魇锁链连接目标2秒，累计造成80/125/170/215/260(+100%法强)魔法伤害，未挣脱则恐惧1.25-2.25秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 15,
            .cd_per = 1,
            .mana = 60,
            .dmg = 80,
            .dmg_per = 45,
            .ap = 1.0,
            .dtype = .magic,
            .range = 425,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "偏执",
            .desc = "致盲所有敌方英雄6秒；可再次施放飞向2500/3250/4000码内一名敌方英雄，造成150/275/400(+120%额外攻击)物理伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 140,
            .cd_per = 25,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 125,
            .dtype = .physical,
            .range = 2500,
            .windup = 0.05,
            .recover = 0.05,
        },
    },
};

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 0 or slot == 2) return qe_mana_by_rank[c.rankIdx(h.rank[slot], 5)];
    if (slot == 3 and h.kit.dyn.recast.active()) return 0;
    return def.abilities[if (slot < 4) slot else 0].mana;
}

pub fn ghost(h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.f[1] > 0 and d.u[1] == 1;
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return h.kit.dyn.f[0] <= 0;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[1] > 0 and d.u[1] == 1) {
        const q_rank = if (d.u[0] > 0) d.u[0] else @max(@as(u8, 1), h.rank[0]);
        const qi = c.rankIdx(q_rank, 5);
        s.ad += q_ad_by_rank[qi];
        s.ms *= 1.0 + q_ms_by_rank[qi];
    }
    if (h.rank[1] > 0) {
        const w_as = w_as_by_rank[c.rankIdx(h.rank[1], 5)];
        s.as_pct += if (d.f[3] > 0) w_as * 2.0 else w_as;
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 2) {
        const pos = c.posOf(g, e);
        if (!c.nearestEnemy(g, e, pos, def.abilities[2].range + 65).isNone()) return true;
        if (cursor) |cur| {
            return !c.nearestEnemy(g, e, cur, 150).isNone() and pos.dist(cur) <= def.abilities[2].range + 65;
        }
        return false;
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 3 or !h.kit.dyn.recast.active()) return false;
    if (h.cd[3] > 0) return true;

    const u = g.w.get(e, .unit) orelse return true;
    const pos = c.posOf(g, e);
    const r_rank = @max(@as(u8, 1), h.rank[3]);
    const r_range = r_range_by_rank[c.rankIdx(r_rank, 3)];

    var target: Entity = .none;
    var best_d: f32 = 1e9;
    for (g.heroes[1 - u.team]) |fe| {
        if (!g.targetable(fe, u.team) or c.kits.realmIsolated(g, e, fe)) continue;
        const fp = c.posOf(g, fe);
        if (fp.dist(pos) > r_range) continue;
        const dc = fp.dist(cursor);
        if (dc < best_d) {
            best_d = dc;
            target = fe;
        }
    }
    if (target.isNone()) return true;

    const d = c.dyn(h);
    _ = d.recast.advance(0);
    var st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    st.haste += c.items.extraAbilityHaste(h, 3);
    h.cd[3] = def.abilities[3].cooldown(r_rank, st);
    h.cd_max[3] = h.cd[3];

    d.ent[2] = target;
    d.u[4] = r_rank;
    d.f[8] = 3.0;
    if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .unstoppable, .value = 1, .time = 3.0 });
    _ = c.effect.dashUnit(g, e, .{ .cursor = c.posOf(g, target), .range = r_range, .speed = r_dash_speed, .wall_mode = .free });
    return true;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    if (h.kit.dyn.f[0] <= 0) {
        const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
        return .{
            .bonus = st.ad * p_bonus_ratio,
            .hit_style = .cleave,
        };
    }
    return .{};
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const d = c.dyn(h);

    if (d.f[0] <= 0) {
        d.f[0] = p_cooldown;
        const st = (g.w.get(e, .stats) orelse return).*;
        const pos = c.posOf(g, e);
        const aoe_dmg = st.ad * p_ad_ratio;
        const others = c.effect.queryCircle(g, e, u.team, pos, p_aoe_radius, .{ .exclude = target });
        for (others.slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            g.hit(.{ .src = e, .dst = dst, .amount = aoe_dmg, .dtype = .physical, .flags = .{ .proc = true }, .style = .cleave });
        }
        const total_hits = 1 + others.len;
        const per_target_heal = c.effect.levelLerp(h.level, p_heal_min, p_heal_max) + p_heal_ap * st.ap;
        _ = c.effect.healUnit(g, e, e, per_target_heal * @as(f32, @floatFromInt(total_hits)));
        g.fx(pos, .{ .kind = .ring, .dur = 0.25, .radius = p_aoe_radius, .color = def.color });
    } else {
        d.f[0] = @max(0, d.f[0] - 1.0);
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = dealt;
    const d = c.dyn(h);
    if (d.f[1] > 0 and flags.ability and tu.kind == .hero and d.ent[0].isNone()) {
        const dp = c.posOf(g, dst);
        if (Vec2.segDist(dp, d.pt[0], d.pt[1]) <= q_trail_width) {
            d.ent[0] = dst;
            d.pt[2] = dp;
            d.u[7] = 0;
            if (g.w.get(dst, .buffs)) |bf| {
                bf.add(.{ .kind = .stats, .value = q_mark_val, .time = d.f[1], .dur = d.f[1], .src = src });
            }
            if (g.fields.spawnGroundZone(src, c.teamOf(g, src), dp, q_trail_width * 0.75, d.f[1], 0, 0, .physical)) |fi| {
                g.fields.list[fi].slot = 0;
                g.fields.list[fi].follow_target = true;
                g.fields.list[fi].target = dst;
            }
        }
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, dtype: c.data.DamageType) void {
    _ = max_hp;
    const d = c.dyn(h);
    if (d.f[2] <= 0) return;

    const b = g.w.get(e, .buffs);
    const ss_gone = if (b) |buffs| !buffs.has(.spell_shield) else false;
    const hp = g.w.get(e, .health) orelse return;
    const src = hp.last_src;

    const is_ability = ss_gone or dtype == .magic or hasAbilityEventFrom(g, src) or isNonMeleeAttackHit(g, src);
    if (!is_ability) return;

    hp.hp = @min(hp.max, hp.hp + dealt);
    if (b) |buffs| buffs.remove(.spell_shield);
    d.f[2] = 0;
    d.f[3] = w_buff_dur;
    const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = face, .radius = 150, .a = &def.abilities[1], .src = e } });
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            const bonus_ad = bonusAd(h, ctx.stats);
            const q_dmg = 65.0 + 45.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1)) + 0.85 * bonus_ad;
            const start = pos.add(dir.mul(u.radius));
            const q_proj = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = q_speed,
                .range = ctx.spell.def.range,
                .width = q_width,
                .dmg = q_dmg,
                .dtype = .physical,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = def.color,
            });
            d.pt[0] = pos;
            d.pt[1] = pos.add(dir.mul(ctx.spell.def.range));
            d.f[1] = q_trail_dur;
            d.u[0] = ctx.spell.rank;
            d.u[1] = 1;
            d.ent[0] = .none;
            d.ent[3] = q_proj;
            g.fields.clearSlot(g, e, 0);
            if (g.fields.spawnGroundZone(e, u.team, pos, q_trail_width, q_trail_dur, 0, 0, .physical)) |fi| {
                g.fields.list[fi].shape = .segment;
                g.fields.list[fi].p = pos;
                g.fields.list[fi].p2 = start.add(dir.mul(40));
                g.fields.list[fi].half_width = q_trail_width;
                g.fields.list[fi].slot = 0;
            }
        },
        1 => {
            d.f[2] = w_shield_dur;
            d.u[2] = ctx.spell.rank;
            if (g.w.get(e, .buffs)) |b| b.add(.{ .kind = .spell_shield, .value = 1, .time = w_shield_dur + 0.1 });
        },
        2 => {
            var tgt: Entity = .none;
            var best_d: f32 = 1e9;
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const tu = r.get(.unit);
                if (tu.kind.structure() or !g.targetable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
                const tp = r.get(.pos).p;
                if (tp.dist(pos) > ctx.spell.def.range + tu.radius + 40) continue;
                const cd = tp.dist(ctx.cursor);
                if (cd < best_d) {
                    best_d = cd;
                    tgt = r.e;
                }
            }
            if (tgt.isNone()) return;
            d.ent[1] = tgt;
            d.f[4] = e_tether_dur;
            d.f[5] = 0;
            d.f[6] = ctx.dmg;
            d.u[3] = ctx.spell.rank;
            d.u[5] = 0;
            g.fields.clearSlot(g, e, 2);
            const tgt_u = g.w.get(tgt, .unit) orelse return;
            const tgt_p = c.posOf(g, tgt);
            if (g.fields.spawnTether(e, tgt, u.team, pos, e_break_range + tgt_u.radius, e_tether_dur + 0.1, 0, .magic)) |ti| {
                g.fields.list[ti].slot = 2;
                g.fields.list[ti].resolve_pull = false;
                g.fields.list[ti].follow_owner = true;
            }
            if (g.fields.spawnGroundZone(e, u.team, tgt_p, 170.0, e_tether_dur + 0.1, 0, 0, .magic)) |zi| {
                g.fields.list[zi].slot = 2;
                g.fields.list[zi].follow_target = true;
                g.fields.list[zi].target = tgt;
            }
        },
        3 => {
            const full_cd = h.cd[3];
            d.recast.arm(full_cd, r_nearsight_dur, 2);
            h.cd[3] = 0;
            d.f[7] = r_nearsight_dur;
            d.u[4] = ctx.spell.rank;
            for (g.heroes[1 - u.team]) |fe| {
                if (g.aliveUnit(fe) != null and !c.kits.realmIsolated(g, e, fe)) {
                    if (g.w.get(fe, .buffs)) |bf| {
                        if (bf.has(.spell_shield)) {
                            bf.remove(.spell_shield);
                        } else {
                            bf.add(.{ .kind = .nearsight, .value = 1.0, .time = r_nearsight_dur, .dur = r_nearsight_dur, .src = e });
                        }
                    }
                }
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);

    // Emit Q windup telegraph_rect once when cast begins.
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if (d.u[6] == 0) {
            d.u[6] = 1;
            const u = g.w.get(e, .unit) orelse return;
            const dir = c.dirTo(pos, h.cast.at);
            const start = pos.add(dir.mul(u.radius));
            const qa = &def.abilities[0];
            g.fx(start, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = qa.range,
                .width = qa.radius,
                .dir = dir.angle(),
                .to = start.add(dir.mul(qa.range)),
                .team = u.team,
                .color = style.ui.mp,
            });
        }
    } else {
        d.u[6] = 0;
    }

    if (d.f[0] > 0) d.f[0] = @max(0, d.f[0] - c.dt);

    if (d.f[1] > 0) {
        d.f[1] = @max(0, d.f[1] - c.dt);
        if (!d.ent[3].isNone()) {
            const p2_now: Vec2 = if (g.w.get(d.ent[3], .proj) != null) c.posOf(g, d.ent[3]) else blk: {
                d.ent[3] = .none;
                break :blk d.pt[1];
            };
            for (&g.fields.list) |*fl| {
                if (fl.kind == .ground_zone and fl.shape == .segment and fl.slot == 0 and fl.owner.eql(e) and !fl.follow_target) {
                    if (vec2Eql(fl.p, d.pt[0])) fl.p2 = p2_now;
                }
            }
        }
        if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null and d.u[7] < 5) {
            const mp = c.posOf(g, d.ent[0]);
            if (mp.dist(d.pt[2]) >= 120.0) {
                if (g.fields.spawnGroundZone(e, c.teamOf(g, e), d.pt[2], q_trail_width * 0.85, d.f[1], 0, 0, .physical)) |bi| {
                    g.fields.list[bi].shape = .segment;
                    g.fields.list[bi].p = d.pt[2];
                    g.fields.list[bi].p2 = mp;
                    g.fields.list[bi].half_width = q_trail_width * 0.85;
                    g.fields.list[bi].slot = 0;
                }
                d.pt[2] = mp;
                d.u[7] += 1;
            }
        }
        const on_line = Vec2.segDist(pos, d.pt[0], d.pt[1]) <= q_trail_width;
        const on_marked = !d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null and pos.dist(c.posOf(g, d.ent[0])) <= q_trail_width;
        var on_crumb = false;
        if (!on_line and !on_marked and d.u[7] > 0) {
            for (&g.fields.list) |*fl| {
                if (fl.kind == .ground_zone and fl.shape == .segment and fl.slot == 0 and fl.owner.eql(e) and !vec2Eql(fl.p, d.pt[0])) {
                    if (Vec2.segDist(pos, fl.p, fl.p2) <= fl.half_width) {
                        on_crumb = true;
                        break;
                    }
                }
            }
        }
        d.u[1] = if (d.f[1] > 0 and (on_line or on_marked or on_crumb)) 1 else 0;
        if (d.f[1] <= 0) {
            d.ent[0] = .none;
            d.ent[3] = .none;
            d.u[7] = 0;
            g.fields.clearSlot(g, e, 0);
        }
    } else {
        d.u[1] = 0;
    }

    if (d.f[2] > 0) {
        d.f[2] -= c.dt;
        const has_ss = if (g.w.get(e, .buffs)) |b| b.has(.spell_shield) else false;
        if (!has_ss) {
            d.f[2] = 0;
            d.f[3] = w_buff_dur;
            const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
            g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 150, .a = &def.abilities[1], .src = e } });
        } else if (d.f[2] <= 0) {
            d.f[2] = 0;
            if (g.w.get(e, .buffs)) |b| b.remove(.spell_shield);
        }
    }

    if (d.f[3] > 0) d.f[3] = @max(0, d.f[3] - c.dt);

    if (!d.ent[1].isNone() and d.f[4] > 0) {
        const tu = g.aliveUnit(d.ent[1]);
        if (tu == null or c.posOf(g, d.ent[1]).dist(pos) > e_break_range + tu.?.radius) {
            d.ent[1] = .none;
            d.f[4] = 0;
            g.fields.clearSlot(g, e, 2);
        } else {
            d.f[4] -= c.dt;
            d.f[5] += c.dt;
            while (d.f[5] >= 0.5 and d.u[5] < 4) {
                d.f[5] -= 0.5;
                d.u[5] += 1;
                g.hit(.{ .src = e, .dst = d.ent[1], .amount = d.f[6] * 0.25, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
            }
            if (d.f[4] <= 0) {
                while (d.u[5] < 4) {
                    d.u[5] += 1;
                    g.hit(.{ .src = e, .dst = d.ent[1], .amount = d.f[6] * 0.25, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                }
                const tp = c.posOf(g, d.ent[1]);
                const fear_dur = e_fear_by_rank[c.rankIdx(d.u[3], 5)];
                _ = c.effect.applyCc(g, e, d.ent[1], .fear, fear_dur, 0);
                g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 120, .a = &def.abilities[2], .src = e } });
                g.fields.clearSlot(g, e, 2);
                d.ent[1] = .none;
                d.f[4] = 0;
            }
        }
    }

    if (d.f[7] > 0) d.f[7] = @max(0, d.f[7] - c.dt);

    if (d.recast.tick(c.dt)) |full_cd| {
        h.cd[3] = full_cd;
        h.cd_max[3] = full_cd;
    }

    if (!d.ent[2].isNone()) {
        if (g.aliveUnit(d.ent[2]) == null or d.f[8] <= 0) {
            finishUltFlight(g, e, d);
        } else {
            d.f[8] -= c.dt;
            const tp = c.posOf(g, d.ent[2]);
            const dist = pos.dist(tp);
            if (dist <= 110) {
                const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
                const b_ad = bonusAd(h, st);
                const r_dmg = r_dmg_by_rank[c.rankIdx(d.u[4], 3)] + 1.20 * b_ad;
                g.hit(.{ .src = e, .dst = d.ent[2], .amount = r_dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_burst });
                g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 220, .a = &def.abilities[3], .src = e } });
                const land = c.kits.clampPos(g, e, g.nav.snap(tp.add(c.dirTo(tp, pos).mul(65))));
                if (g.w.get(e, .pos)) |p_comp| {
                    p_comp.p = land;
                    p_comp.prev = land;
                }
                if (g.w.get(e, .attack)) |at| at.cd = 0;
                finishUltFlight(g, e, d);
            } else if (g.w.get(e, .mover)) |m| {
                m.dash_vel = c.dirTo(pos, tp).mul(r_dash_speed);
                m.dash_t = @max(c.dt * 2, dist / r_dash_speed);
                m.dash_slot = 3;
            }
        }
    }
}

pub fn aiCombo(
    g: *Game,
    e: Entity,
    h: *c.comp.Hero,
    st: *c.data.Stats,
    p: Vec2,
    slot: u8,
    a: *const c.data.Ability,
    tp: Vec2,
    vel: Vec2,
    dist: f32,
    ehp: *const c.comp.Health,
) bool {
    const r_rank = @max(@as(u8, 1), h.rank[3]);
    const r_range = r_range_by_rank[c.rankIdx(r_rank, 3)];
    return switch (slot) {
        3 => if (h.kit.dyn.recast.active() and dist <= r_range) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            break :blk true;
        } else if (!h.kit.dyn.recast.active() and dist <= r_range and (dist > st.range + 200 or ehp.hp < ehp.max * 0.85)) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            break :blk true;
        } else false,
        0 => if (dist <= a.range * 0.92) blk: {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
            break :blk true;
        } else false,
        2 => if (dist <= a.range) blk: {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            break :blk true;
        } else false,
        1 => if (dist <= st.range + 220) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            break :blk true;
        } else false,
        else => false,
    };
}

fn vec2Eql(a: Vec2, b: Vec2) bool {
    return a.x == b.x and a.y == b.y;
}

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0, st.ad - base_ad);
}

fn hasAbilityEventFrom(g: *const Game, src: Entity) bool {
    if (src.isNone()) return false;
    for (g.events.items) |ev| switch (ev) {
        .release => |r| if (r.src.eql(src)) return true,
        .area => |ar| if (ar.src.eql(src)) return true,
        else => {},
    };
    return false;
}

fn isNonMeleeAttackHit(g: *const Game, src: Entity) bool {
    const at = g.w.get(src, .attack) orelse return false;
    return at.proj_speed <= 0 and at.anim < 0.99;
}

fn finishUltFlight(g: *Game, e: Entity, d: *c.kits.DynState) void {
    d.ent[2] = .none;
    d.f[8] = 0;
    if (g.w.get(e, .mover)) |m| {
        m.dash_t = 0;
        m.dash_slot = 255;
    }
    if (g.w.get(e, .buffs)) |b| b.remove(.unstoppable);
}

// ========================================================================= Tests

fn prepDuel(g: *Game) struct { p: Entity, foe: Entity } {
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    return .{ .p = p, .foe = foe };
}

test "nocturne: passive umbra blades cleaves nearby enemies, heals, and enters 12s cd" {
    const g = try c.testDuel(.nocturne);
    defer g.destroy();
    const d = prepDuel(g);

    const extra_minion = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6460, .y = 7100 }, .prev = .{ .x = 6460, .y = 7100 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
        .health = c.comp.Health{ .hp = 600, .max = 600 },
        .stats = c.data.Stats{ .hp = 600 },
    });
    g.tick();

    const my_hp = g.w.get(d.p, .health).?;
    my_hp.hp = my_hp.max * 0.5;
    const hp_before = my_hp.hp;
    const m_hp_before = g.w.get(extra_minion, .health).?.hp;
    const ph = g.w.get(d.p, .hero).?;

    try c.std.testing.expect(c.kits.empoweredAttack(g, d.p));
    g.command(d.p, .{ .attack = d.foe });
    while (ph.kit.dyn.f[0] <= 0) {
        g.tick();
        if (g.time > 10.0) break;
    }
    g.command(d.p, .stop);

    try c.std.testing.expect(ph.kit.dyn.f[0] > 10.0);
    try c.std.testing.expect(g.w.get(extra_minion, .health).?.hp < m_hp_before);
    try c.std.testing.expect(my_hp.hp > hp_before);
}

test "nocturne: Q duskbringer telegraphs, damages target, trails marked enemy, and grants AD/MS" {
    const g = try c.testDuel(.nocturne);
    defer g.destroy();
    const d = prepDuel(g);

    const st_base = g.w.get(d.p, .stats).?.*;
    const foe_hp0 = g.w.get(d.foe, .health).?.hp;

    g.command(d.p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.10);
    var saw_q_telegraph = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try c.std.testing.expect(saw_q_telegraph);

    c.runSim(g, 0.35);

    try c.std.testing.expect(g.w.get(d.foe, .health).?.hp < foe_hp0);
    var has_q_trail = false;
    for (g.fields.list) |fl| {
        if (fl.kind == .ground_zone and fl.slot == 0 and fl.owner.eql(d.p)) has_q_trail = true;
    }
    try c.std.testing.expect(has_q_trail);
    const st_trail = g.w.get(d.p, .stats).?.*;
    try c.std.testing.expect(st_trail.ad >= st_base.ad + 54.0);
    try c.std.testing.expect(st_trail.ms > st_base.ms * 1.35);

    // Marked enemy moving leaves persistent Dusk Trail breadcrumb segments.
    g.teleport(d.foe, .{ .x = 6720, .y = 7160 });
    g.tick();
    c.runSim(g, 0.05);
    const ph = g.w.get(d.p, .hero).?;
    try c.std.testing.expect(ph.kit.dyn.u[7] >= 1);

    // Stepping off the dusk trail removes the bonus.
    g.teleport(d.p, .{ .x = 6400, .y = 8000 });
    g.tick();
    c.runSim(g, 0.05);
    const st_off = g.w.get(d.p, .stats).?.*;
    try c.std.testing.expect(st_off.ad < st_base.ad + 1.0);
}

test "nocturne: W shroud of darkness passive AS and spell shield block doubles AS" {
    const g = try c.testDuel(.nocturne);
    defer g.destroy();
    const d = prepDuel(g);

    const st_rank5 = g.w.get(d.p, .stats).?.*;
    const base_as = c.data.hero(.nocturne).base.as_pct + c.data.hero(.nocturne).per.as_pct * 17.0;
    try c.std.testing.expect(st_rank5.as_pct >= base_as + 0.49);

    g.command(d.p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    try c.std.testing.expect(g.w.get(d.p, .buffs).?.has(.spell_shield));

    // Enemy CC is blocked and triggers doubled AS (+100% total from W).
    const cc_hit = c.effect.applyCc(g, d.foe, d.p, .stun, 2.0, 0);
    try c.std.testing.expect(!cc_hit);
    c.runSim(g, 0.05);

    try c.std.testing.expect(!g.w.get(d.p, .buffs).?.has(.stun));
    const st_doubled = g.w.get(d.p, .stats).?.*;
    try c.std.testing.expect(st_doubled.as_pct >= base_as + 0.99);
}

test "nocturne: E unspeakable horror deals DoT and fears unbroken target, breaks out of range" {
    const g = try c.testDuel(.nocturne);
    defer g.destroy();
    const d = prepDuel(g);

    const foe_hp0 = g.w.get(d.foe, .health).?.hp;
    g.command(d.p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.2);
    var has_e_tether = false;
    for (g.fields.list) |fl| {
        if (fl.kind == .tether and fl.slot == 2 and fl.owner.eql(d.p)) has_e_tether = true;
    }
    try c.std.testing.expect(has_e_tether);
    c.runSim(g, 2.0);

    try c.std.testing.expect(g.w.get(d.foe, .health).?.hp < foe_hp0);
    try c.std.testing.expect(g.w.get(d.foe, .buffs).?.has(.fear));
    for (g.fields.list) |fl| {
        try c.std.testing.expect(!(fl.kind == .tether and fl.slot == 2 and fl.owner.eql(d.p)));
    }

    // Wait for E cooldown and fear expiry, then test breaking tether.
    c.runSim(g, 11.5);
    g.w.get(d.p, .hero).?.mp = g.w.get(d.p, .stats).?.mp;
    g.teleport(d.foe, .{ .x = 6550, .y = 7000 });
    g.tick();

    g.command(d.p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.2);
    g.teleport(d.foe, .{ .x = 7600, .y = 7000 });
    c.runSim(g, 2.2);
    try c.std.testing.expect(!g.w.get(d.foe, .buffs).?.has(.fear));
}

test "nocturne: R paranoia nearsights enemies and R2 dashes to target for physical damage" {
    const g = try c.testDuel(.nocturne);
    defer g.destroy();
    const d = prepDuel(g);

    g.teleport(d.foe, .{ .x = 7800, .y = 7000 });
    g.tick();
    const foe_hp0 = g.w.get(d.foe, .health).?.hp;

    // R1: applies nearsight to enemy heroes and opens recast window.
    g.command(d.p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7800, .y = 7000 } } });
    c.runSim(g, 0.1);
    const ph = g.w.get(d.p, .hero).?;
    try c.std.testing.expect(ph.kit.dyn.recast.active());
    try c.std.testing.expect(g.w.get(d.foe, .buffs).?.has(.nearsight));

    // R2: dashes to target and deals physical damage.
    g.command(d.p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7800, .y = 7000 } } });
    c.runSim(g, 1.0);

    try c.std.testing.expect(c.posOf(g, d.p).dist(c.posOf(g, d.foe)) <= 150.0);
    try c.std.testing.expect(g.w.get(d.foe, .health).?.hp < foe_hp0);
}
