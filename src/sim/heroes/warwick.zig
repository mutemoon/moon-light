//! Warwick (沃里克) — 祖安怒兽. Clean-room implementation from docs/wiki/warwick.md.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

pub const def: c.data.HeroDef = .{
    .name = "沃里克",
    .title = "祖安怒兽",
    .role = "近战 · 战士/打野",
    .lore = "流淌炼金狂怒的祖安猛兽，嗅到鲜血便会疯狂追猎直至撕碎猎物。",
    .passive = .{ "永恒饥饿", "普攻附带额外魔法伤害，低血量时按所受伤害的 100–250% 回复生命" },
    .base = .{ .hp = 620, .mp = 280, .hp_regen = 1.6, .mp_regen = 1.5, .ad = 65, .armor = 33, .mr = 32, .attack_speed = 0.64, .ms = 335, .range = 150 },
    .per = .{ .hp = 100, .mp = 35, .hp_regen = 0.15, .mp_regen = 0.12, .ad = 3.0, .armor = 4.4, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .abilities = .{
        .{
            .style = .arc_slash,
            .windup = 0.18,
            .recover = 0.10,
            .name = "野兽撕咬",
            .desc = "撕咬 365 码内敌人造成最大生命%与双加成魔伤并回复 25–75% 伤害；越过目标施放则跳至其身后",
            .kind = .special,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 80,
            .ad = 1.20,
            .ap = 1.00,
            .dtype = .magic,
            .range = q_range,
            .radius = 120,
        },
        .{
            .style = .buff_haste,
            .windup = 0.10,
            .recover = 0.05,
            .name = "血猎",
            .desc = "被动感知全图低血量敌人获 70–110% 攻速与 35–65% 移速（25% 血量以下翻倍）；主动立即唤醒狩猎 8 秒",
            .kind = .special,
            .cd = 80,
            .cd_per = 10,
            .mana = 55,
            .range = 20000,
        },
        .{
            .style = .buff_shield,
            .windup = 0,
            .recover = 0,
            .name = "原始咆哮",
            .desc = "2.5 秒内获得 35–55% 伤害减免；重施或期满时恐惧并减速周围 375 码敌人",
            .kind = .special,
            .cd = 15,
            .cd_per = 1,
            .mana = 40,
            .radius = e_radius,
            .cc = .fear,
            .cc_amt = 1,
            .cc_dur = e_fear_dur,
        },
        .{
            .style = .ult_control,
            .windup = 0.10,
            .recover = 0.10,
            .name = "无尽撕咬",
            .desc = "不可阻挡地飞扑 250% 移速距离，压制首位命中英雄 1.5 秒并撕咬造成魔伤与 100% 等额治疗",
            .kind = .special,
            .cd = 110,
            .cd_per = 20,
            .mana = 100,
            .dmg = 175,
            .dmg_per = 175,
            .dtype = .magic,
            .range = 850,
            .radius = 110,
            .cc = .suppress,
            .cc_amt = 1,
            .cc_dur = r_suppress_dur,
        },
    },
    .visual_base = .brawl,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .boots, .botrk, .steelcaps, .stridebreaker, .spirit_visage, .deaths_dance, .thornmail },
};

// DynState layout (all below f[11]/u[7]):
// f[0] = W active hunt remaining time
// f[1] = E damage reduction remaining time
// f[2] = E saved full CD
// f[3] = R leap / suppression remaining time
// f[4] = R total magic damage stored
// f[5] = R elapsed suppression time
// u[0] = W hunt tier (0 = off, 1 = normal, 2 = <=25% HP doubled)
// u[1] = E active rank (0 = off, 1..5 = active)
// u[2] = R state (0 = idle, 1 = leaping, 2 = suppressing)
// u[3] = R rank (1..3)
// u[4] = R strikes delivered (0..3)
// u[5] = Q hold-dash active (0 = off, 1 = leaping behind)
// u[6] = R visual flurry beats delivered (0..4)
// ent[0] = R suppressed target
// ent[1] = W active hunted target

const q_range: f32 = 365.0;
const q_pct_table = [5]f32{ 0.06, 0.07, 0.08, 0.09, 0.10 };
const q_heal_table = [5]f32{ 0.25, 0.375, 0.50, 0.625, 0.75 };
const w_active_dur: f32 = 8.0;
const w_passive_tag: f32 = 501.0;
const w_active_tag: f32 = 502.0;
const w_as_table = [5]f32{ 0.70, 0.80, 0.90, 1.00, 1.10 };
const w_ms_table = [5]f32{ 0.35, 0.425, 0.50, 0.575, 0.65 };
const e_dur: f32 = 2.5;
const e_radius: f32 = 375.0;
const e_dr_table = [5]f32{ 0.35, 0.40, 0.45, 0.50, 0.55 };
const e_fear_dur: f32 = 1.0;
const e_slow_amt: f32 = 0.35;
const e_slow_dur: f32 = 1.5;
const r_suppress_dur: f32 = 1.5;
const r_strike_times = [3]f32{ 0.25, 0.75, 1.25 };
const r_flurry_times = [4]f32{ 0.28, 0.56, 0.84, 1.12 };

fn findMark(b: *const c.comp.Buffs, src: Entity, tag: f32) ?usize {
    for (b.list, 0..) |x, i| {
        if (x.kind == .stats and x.dur == tag and x.src.eql(src) and x.time > 0) return i;
    }
    return null;
}

fn setMark(b: *c.comp.Buffs, src: Entity, tag: f32, val: f32, dur: f32) void {
    if (findMark(b, src, tag)) |idx| {
        b.list[idx].value = val;
        b.list[idx].time = dur;
        return;
    }
    b.add(.{ .kind = .stats, .value = val, .time = dur, .dur = tag, .src = src });
}

fn clearMark(b: *c.comp.Buffs, src: Entity, tag: f32) void {
    if (findMark(b, src, tag)) |idx| {
        b.list[idx] = .{};
        b.settle();
    }
}

fn bonusAdOf(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn passiveMagicDamage(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base = c.effect.levelLerp(h.level, 6.0, 50.0);
    return base + 0.15 * bonusAdOf(h, st) + 0.10 * st.ap;
}

fn passiveHealMult(hp: *const c.comp.Health) f32 {
    if (hp.max <= 0) return 0;
    const frac = hp.hp / hp.max;
    if (frac >= 0.50) return 0;
    const t = std.math.clamp((0.50 - frac) / 0.25, 0.0, 1.0);
    return 1.0 + 1.5 * t; // 100% at <50% HP up to 250% at <=25% HP
}

fn findQTarget(g: *Game, e: Entity, pos: Vec2, cursor: Vec2) Entity {
    const team = c.teamOf(g, e);
    var best: Entity = .none;
    var best_cd: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > q_range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_cd) {
            best_cd = cd;
            best = r.e;
        }
    }
    return best;
}

fn releaseE(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[1] == 0) return;
    const saved_cd = d.f[2];
    d.u[1] = 0;
    d.f[1] = 0;
    d.f[2] = 0;
    h.cd[2] = saved_cd;
    h.cd_max[2] = saved_cd;

    const pos = c.posOf(g, e);
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), pos, e_radius, .{});
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = e_radius, .a = &def.abilities[2], .src = e } });
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        _ = c.effect.applyCc(g, e, dst, .fear, e_fear_dur, 1.0);
        _ = c.effect.applyCc(g, e, dst, .slow, e_slow_dur, e_slow_amt);
    }
}

fn startSuppress(g: *Game, e: Entity, h: *c.comp.Hero, tgt: Entity) void {
    const d = c.dyn(h);
    if (g.w.get(e, .mover)) |m| {
        m.dash_t = 0;
        m.dash_slot = 255;
        c.movement.stop(m);
    }
    if (g.w.get(e, .pos)) |pos| {
        pos.p = c.kits.clampPos(g, e, g.nav.snap(pos.p));
        pos.face = c.dirTo(pos.p, c.posOf(g, tgt)).angle();
    }
    d.u[2] = 2;
    d.ent[0] = tgt;
    d.f[3] = r_suppress_dur;
    d.f[5] = 0;
    d.u[4] = 0;
    d.u[6] = 0;
    h.cast_lock = @max(h.cast_lock, r_suppress_dur);
    _ = c.effect.applyCc(g, e, tgt, .suppress, r_suppress_dur, 1.0);
    const dir = c.dirTo(c.posOf(g, e), c.posOf(g, tgt)).angle();
    g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = dir, .radius = 120.0, .a = &def.abilities[3], .src = e, .variant = 0 } });
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;

    if (d.u[5] > 0) {
        const m = g.w.get(e, .mover);
        if (m == null or m.?.dash_t <= 0 or m.?.dash_slot != 0) d.u[5] = 0;
    }

    // Blood Hunt passive & active sensing across map.
    if (d.f[0] > 0) {
        d.f[0] = @max(0.0, d.f[0] - c.dt);
        if (d.f[0] <= 0) d.ent[1] = .none;
    }
    var tier: u8 = 0;
    if (h.rank[1] > 0) {
        if (d.f[0] > 0) tier = 1;
        for (g.heroes[1 - u.team]) |fe| {
            const fb = g.w.get(fe, .buffs);
            if (g.aliveUnit(fe) == null) {
                if (fb) |b| {
                    clearMark(b, e, w_passive_tag);
                    clearMark(b, e, w_active_tag);
                }
                continue;
            }
            const ehp = g.w.get(fe, .health) orelse continue;
            if (ehp.max <= 0) continue;
            const frac = ehp.hp / ehp.max;
            if (frac <= 0.25) {
                tier = 2;
            } else if (frac < 0.50) {
                tier = @max(tier, 1);
            }
            if (fb) |b| {
                if (frac < 0.50) {
                    setMark(b, e, w_passive_tag, w_passive_tag, 0.30);
                    clearMark(b, e, w_active_tag);
                } else {
                    clearMark(b, e, w_passive_tag);
                    if (d.f[0] > 0 and d.ent[1].eql(fe)) {
                        setMark(b, e, w_active_tag, w_active_tag, 0.30);
                    } else {
                        clearMark(b, e, w_active_tag);
                    }
                }
            }
        }
    }
    d.u[0] = tier;

    // E Primal Howl countdown.
    if (d.u[1] > 0) {
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) releaseE(g, e, h);
    }

    // R Infinite Duress leap & suppression.
    if (d.u[2] == 1) {
        const pos = c.posOf(g, e);
        const hit = c.nearestHero(g, e, pos, 110.0);
        if (!hit.isNone()) {
            startSuppress(g, e, h, hit);
        } else {
            d.f[3] -= c.dt;
            const m = g.w.get(e, .mover);
            if (d.f[3] <= 0 or (m != null and m.?.dash_t <= 0)) {
                const edge_hit = c.nearestHero(g, e, pos, 130.0);
                if (!edge_hit.isNone()) {
                    startSuppress(g, e, h, edge_hit);
                } else {
                    d.u[2] = 0;
                    d.f[3] = 0;
                    d.f[4] = 0;
                }
            }
        }
    } else if (d.u[2] == 2) {
        const tgt = d.ent[0];
        if (g.aliveUnit(tgt) == null or (if (g.w.get(e, .buffs)) |b| c.effect.blocksCast(b) else false)) {
            d.u[2] = 0;
            d.f[3] = 0;
            d.u[6] = 0;
            d.ent[0] = .none;
            h.cast_lock = 0;
            return;
        }
        d.f[3] -= c.dt;
        d.f[5] += c.dt;
        const st = g.w.get(e, .stats).?.*;
        const tst = g.w.get(tgt, .stats).?.*;
        while (d.u[4] < 3 and d.f[5] >= r_strike_times[d.u[4]]) {
            d.u[4] += 1;
            const chunk = d.f[4] / 3.0;
            g.hit(.{ .src = e, .dst = tgt, .amount = chunk, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
            const mitigated = c.combat.mitigate(chunk, .magic, st, tst);
            _ = c.effect.healUnit(g, e, e, mitigated);
        }
        while (d.u[6] < r_flurry_times.len and d.f[5] >= r_flurry_times[d.u[6]]) {
            d.u[6] += 1;
            const v_idx: u8 = if (d.u[6] % 2 == 1) 1 else 2;
            const dir = c.dirTo(c.posOf(g, e), c.posOf(g, tgt)).angle();
            g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = dir, .radius = 120.0, .a = &def.abilities[3], .src = e, .variant = v_idx } });
        }
        if (d.f[3] <= 0) {
            d.u[2] = 0;
            d.f[3] = 0;
            d.f[4] = 0;
            d.f[5] = 0;
            d.u[6] = 0;
            d.ent[0] = .none;
        }
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[0] == 0 or h.rank[1] == 0) return;
    const r_idx = c.rankIdx(h.rank[1], 5);
    const mult: f32 = if (d.u[0] >= 2) 2.0 else 1.0;
    s.as_pct += w_as_table[r_idx] * mult;
    s.ms *= 1.0 + w_ms_table[r_idx] * mult;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 80.0 + 5.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)),
        1 => 55.0,
        2 => if (c.dynConst(h).u[1] > 0) 0.0 else 40.0,
        3 => 100.0,
        else => 0.0,
    };
}

pub fn damageMult(g: *const Game, dst: Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    _ = g;
    _ = dst;
    _ = dtype;
    const d = c.dynConst(h);
    if (d.u[1] == 0) return 1.0;
    return 1.0 - e_dr_table[c.rankIdx(d.u[1], 5)];
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const st = g.w.get(e, .stats) orelse return .{};
    return .{ .magic_bonus = passiveMagicDamage(h, st.*) };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const tu = g.aliveUnit(target) orelse return;
    if (tu.kind.structure()) return;
    const hp = g.w.get(e, .health) orelse return;
    const mult = passiveHealMult(hp);
    if (mult <= 0) return;
    const st = (g.w.get(e, .stats) orelse return).*;
    const tst = (g.w.get(target, .stats) orelse return).*;
    const dealt = c.combat.mitigate(passiveMagicDamage(h, st), .magic, st, tst);
    _ = c.effect.healUnit(g, e, e, dealt * mult);
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = h;
    if (slot == 0) {
        const pos = c.posOf(g, e);
        return !findQTarget(g, e, pos, cursor orelse pos).isNone();
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot != 2) return false;
    const d = c.dyn(h);
    if (d.u[1] == 0) return false;
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
    releaseE(g, e, h);
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    switch (ctx.slot) {
        0 => {
            const pos = c.posOf(ctx.g, ctx.e);
            const tgt = findQTarget(ctx.g, ctx.e, pos, ctx.cursor);
            if (tgt.isNone()) {
                ctx.h.cd[0] = 0;
                ctx.h.mp += manaCost(ctx.h, 0);
                return;
            }
            const r_idx = c.rankIdx(ctx.spell.rank, 5);
            const thp = ctx.g.w.get(tgt, .health) orelse return;
            const tst = ctx.g.w.get(tgt, .stats).?.*;
            const tpos = c.posOf(ctx.g, tgt);
            const tu = ctx.g.w.get(tgt, .unit).?;

            // Hold-Q simulation: if cursor is past the target relative to Warwick, leap behind target.
            const to_tgt = tpos.sub(pos);
            const past = ctx.cursor.sub(tpos).dot(to_tgt.norm()) > 30.0 or ctx.cursor.dist(pos) > to_tgt.len() + 40.0;
            if (past) {
                const behind = tpos.add(to_tgt.norm().mul(tu.radius + 65.0 + 35.0));
                if (c.effect.dashUnit(ctx.g, ctx.e, .{
                    .cursor = behind,
                    .range = pos.dist(behind),
                    .min_dist = pos.dist(behind),
                    .speed = 1400.0,
                    .slot = 0,
                    .wall_mode = .cross_if_landable,
                    .arc_h = 0.85,
                })) {
                    d.u[5] = 1;
                }
            }

            const q_dir = c.dirTo(pos, tpos).angle();
            ctx.g.emit(.{ .area = .{ .p = tpos, .dir = q_dir, .radius = 120.0, .a = &def.abilities[0], .src = ctx.e, .variant = if (past) @as(u8, 1) else 0 } });

            const raw_dmg = thp.max * q_pct_table[r_idx] + 1.20 * ctx.stats.ad + 1.00 * ctx.stats.ap;
            const total_raw = raw_dmg + passiveMagicDamage(ctx.h, ctx.stats);
            ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = raw_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .arc_slash });
            ctx.g.hit(.{ .src = ctx.e, .dst = tgt, .amount = passiveMagicDamage(ctx.h, ctx.stats), .dtype = .magic, .flags = .{ .proc = true }, .style = .arc_slash });

            const mitigated = c.combat.mitigate(total_raw, .magic, ctx.stats, tst);
            _ = c.effect.healUnit(ctx.g, ctx.e, ctx.e, mitigated * q_heal_table[r_idx]);
            if (ctx.g.w.get(ctx.e, .health)) |my_hp| {
                const p_mult = passiveHealMult(my_hp);
                if (p_mult > 0) {
                    const p_dealt = c.combat.mitigate(passiveMagicDamage(ctx.h, ctx.stats), .magic, ctx.stats, tst);
                    _ = c.effect.healUnit(ctx.g, ctx.e, ctx.e, p_dealt * p_mult);
                }
            }
        },
        1 => {
            d.f[0] = w_active_dur;
            d.u[0] = @max(d.u[0], 1);
            const nearest = c.nearestHero(ctx.g, ctx.e, c.posOf(ctx.g, ctx.e), 20000.0);
            d.ent[1] = nearest;
            if (!nearest.isNone()) {
                if (ctx.g.w.get(nearest, .unit)) |nu| nu.reveal = @max(nu.reveal, 4.0);
                if (ctx.g.w.get(nearest, .buffs)) |nb| {
                    const nhp = ctx.g.w.get(nearest, .health);
                    const low = nhp != null and nhp.?.max > 0 and (nhp.?.hp / nhp.?.max) < 0.50;
                    if (low) {
                        setMark(nb, ctx.e, w_passive_tag, w_passive_tag, 0.30);
                        clearMark(nb, ctx.e, w_active_tag);
                    } else {
                        setMark(nb, ctx.e, w_active_tag, w_active_tag, 0.30);
                        clearMark(nb, ctx.e, w_passive_tag);
                    }
                }
            }
        },
        2 => {
            d.u[1] = @max(1, ctx.spell.rank);
            d.f[1] = e_dur;
            d.f[2] = ctx.h.cd[2];
            ctx.h.cd[2] = 0;
        },
        3 => {
            const leap_range = ctx.stats.ms * 2.5;
            const speed = @max(1400.0, ctx.stats.ms * 4.0);
            if (!c.effect.dashUnit(ctx.g, ctx.e, .{
                .cursor = ctx.cursor,
                .range = leap_range,
                .min_dist = leap_range,
                .speed = speed,
                .slot = 3,
                .wall_mode = .cross_if_landable,
                .arc_h = 0.95,
            })) {
                ctx.h.cd[3] = 0;
                ctx.h.mp += manaCost(ctx.h, 3);
                return;
            }
            const r_idx = c.rankIdx(ctx.spell.rank, 3);
            const base_r = 175.0 + 175.0 * @as(f32, @floatFromInt(r_idx));
            d.u[2] = 1;
            d.u[3] = @max(1, ctx.spell.rank);
            d.f[3] = leap_range / speed + 0.15;
            d.f[4] = base_r + 1.67 * bonusAdOf(ctx.h, ctx.stats);
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                b.add(.{ .kind = .unstoppable, .value = 1, .time = d.f[3] });
            }
        },
        else => {},
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const ehp = ctx.ehp;
    const d = c.dynConst(ctx.h);
    return switch (ctx.slot) {
        0 => if (dist <= q_range) blk: {
            const behind = if (ehp.hp < ehp.max * 0.50) tp.add(c.dirTo(ctx.p, tp).mul(110.0)) else tp;
            g.command(e, .{ .cast = .{ .slot = 0, .at = behind } });
            break :blk true;
        } else false,
        1 => if (dist <= 1600.0 and d.u[0] == 0) blk: {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            break :blk true;
        } else false,
        2 => if (d.u[1] > 0) blk: {
            if (dist <= e_radius * 0.90 and d.f[1] <= 2.0) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
                break :blk true;
            }
            break :blk false;
        } else if (dist <= e_radius) blk: {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            break :blk true;
        } else false,
        3 => if (dist <= ctx.st.ms * 2.5 * 0.90 and ehp.hp < ehp.max * 0.85) blk: {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(ctx.vel.mul(0.15)) } });
            break :blk true;
        } else false,
        else => false,
    };
}

test "warwick P eternal hunger deals bonus magic dmg and heals scaling at <50% and <=25% HP" {
    const g = try c.testDuel(.warwick);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6510, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const php = g.w.get(p, .health).?;
    const st = g.w.get(p, .stats).?.*;
    const passive_raw = passiveMagicDamage(g.w.get(p, .hero).?, st);
    try std.testing.expectApproxEqAbs(@as(f32, 50.0), passive_raw, 0.5);

    // At 48% HP (<50%), passive heals ~112% of mitigated passive magic dmg.
    php.hp = php.max * 0.48;
    const hp_before_40 = php.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    const heal_40 = php.hp - hp_before_40;
    try std.testing.expect(heal_40 > 20.0);

    // At 20% HP (<=25%), passive heals 250% of mitigated passive magic dmg.
    c.runSim(g, 1.5);
    php.hp = php.max * 0.20;
    const hp_before_20 = php.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    const heal_20 = php.hp - hp_before_20;
    try std.testing.expect(heal_20 > heal_40 * 1.6);
}

test "warwick Q jaws of the beast deals %maxHP magic dmg, heals, and hold-Q leaps behind" {
    const g = try c.testDuel(.warwick);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    // Tap Q (cursor on foe): stays in front.
    const start0 = c.posOf(g, p);
    const foe_pos = start0.add(.{ .x = 180, .y = 0 });
    g.teleport(foe, foe_pos);
    g.tick();
    c.runSim(g, 0.05);

    const php = g.w.get(p, .health).?;
    php.hp = php.max * 0.55;
    const my_hp0 = php.hp;
    const fhp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
    c.runSim(g, 0.35);

    try std.testing.expect(g.w.get(foe, .health).?.hp < fhp0 - 150.0);
    try std.testing.expect(php.hp > my_hp0 + 80.0);
    try std.testing.expect(c.posOf(g, p).x < foe_pos.x);

    // Wait Q CD (6s at rank 5) and hold-Q (cursor past foe): leaps behind foe.
    c.runSim(g, 6.2);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    const behind_cursor = foe_pos.add(.{ .x = 160, .y = 0 });
    g.command(p, .{ .cast = .{ .slot = 0, .at = behind_cursor } });
    c.runSim(g, 0.60);
    try std.testing.expect(c.posOf(g, p).x > foe_pos.x);
}

test "warwick W blood hunt grants AS/MS below 50% HP and doubles below 25% HP" {
    const g = try c.testDuel(.warwick);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 7500, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const base_as = g.w.get(p, .stats).?.as_pct;
    const base_ms = g.w.get(p, .stats).?.ms;

    // Below 50% HP -> +110% AS, +65% MS, and passive blood trail mark set.
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max * 0.40;
    c.runSim(g, 0.05);
    try std.testing.expectApproxEqAbs(base_as + 1.10, g.w.get(p, .stats).?.as_pct, 0.02);
    try std.testing.expectApproxEqAbs(base_ms * 1.65, g.w.get(p, .stats).?.ms, 2.0);
    try std.testing.expect(findMark(g.w.get(foe, .buffs).?, p, w_passive_tag) != null);

    // Below 25% HP -> doubled (+220% AS, +130% MS).
    fhp.hp = fhp.max * 0.20;
    c.runSim(g, 0.05);
    try std.testing.expectApproxEqAbs(base_as + 2.20, g.w.get(p, .stats).?.as_pct, 0.02);
    try std.testing.expectApproxEqAbs(base_ms * 2.30, g.w.get(p, .stats).?.ms, 2.0);

    // Heal foe back to full, verify passive mark clears and active W sets active hunt mark + normal tier.
    fhp.hp = fhp.max;
    c.runSim(g, 0.05);
    try std.testing.expectApproxEqAbs(base_as, g.w.get(p, .stats).?.as_pct, 0.02);
    try std.testing.expect(findMark(g.w.get(foe, .buffs).?, p, w_passive_tag) == null);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.20);
    try std.testing.expectApproxEqAbs(base_as + 1.10, g.w.get(p, .stats).?.as_pct, 0.02);
    try std.testing.expect(findMark(g.w.get(foe, .buffs).?, p, w_active_tag) != null);
}

test "warwick E primal howl reduces damage by 55% and recast fears enemies" {
    const g = try c.testDuel(.warwick);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6560, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    const php = g.w.get(p, .health).?;
    const hp0 = php.hp;
    g.hit(.{ .src = foe, .dst = p, .amount = 200, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.05);
    const unmitigated = hp0 - php.hp;
    try std.testing.expectApproxEqAbs(@as(f32, 200.0), unmitigated, 1.0);

    // Cast E1: 55% damage reduction at rank 5 -> 90 damage from 200 true damage.
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);
    const hp1 = php.hp;
    g.hit(.{ .src = foe, .dst = p, .amount = 200, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.05);
    const reduced = hp1 - php.hp;
    try std.testing.expectApproxEqAbs(@as(f32, 90.0), reduced, 1.0);

    // Recast E2: fears and slows foe, ends DR.
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.05);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.fear));
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(g.w.get(p, .hero).?.cd[2] > 0);
}

test "warwick R infinite duress leaps, suppresses 1.5s, deals magic dmg, and heals 100%" {
    const g = try c.testDuel(.warwick);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const php = g.w.get(p, .health).?;
    php.hp = php.max * 0.50;
    const my_hp0 = php.hp;
    const fhp0 = g.w.get(foe, .health).?.hp;
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    const p_st = g.w.get(p, .stats).?.*;
    const f_st = g.w.get(foe, .stats).?.*;
    const expected = c.combat.mitigate(525.0 + 1.67 * bonusAdOf(g.w.get(p, .hero).?, p_st), .magic, p_st, f_st);

    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.45);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.suppress));

    c.runSim(g, 1.55);
    const dealt = fhp0 - g.w.get(foe, .health).?.hp;
    const healed = php.hp - my_hp0;
    try std.testing.expectApproxEqAbs(expected, dealt, 18.0);
    try std.testing.expect(healed >= expected * 0.90);
}

test "warwick aiCombo engages enemy in range" {
    const g = try c.testDuel(.warwick);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6560, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    var st = g.w.get(p, .stats).?.*;
    const ehp = g.w.get(foe, .health).?;
    const casted = aiCombo(.{ .g = g, .e = p, .h = h, .st = &st, .p = c.posOf(g, p), .slot = 0, .a = &def.abilities[0], .tp = c.posOf(g, foe), .vel = .{}, .dist = 160.0, .ehp = ehp });
    try std.testing.expect(casted);
    c.runSim(g, 0.25);
    try std.testing.expect(h.cd[0] > 0);
}
