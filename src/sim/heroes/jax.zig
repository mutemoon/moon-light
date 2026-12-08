//! Jax (Grandmaster at Arms) — clean-room hero kit from docs/wiki/jax.md.
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

pub const def: c.data.HeroDef = .{
    .name = "贾克斯",
    .title = "武器大师",
    .role = "近战 · 战士",
    .lore = "夜灯照长锋，百般兵器皆在手中；愈战愈疾，攻守随心。",
    .passive = .{ "无尽攻击", "普攻叠加攻速（最多 8 层）；河道闲置垂钓获金币与短暂法强" },
    .base = .{
        .hp = 665,
        .mp = 339,
        .hp_regen = 1.7,
        .mp_regen = 1.5,
        .ad = 68,
        .armor = 36,
        .mr = 32,
        .attack_speed = 0.638,
        .ms = 350,
        .range = 125,
    },
    .per = .{
        .hp = 103,
        .mp = 52,
        .hp_regen = 0.11,
        .mp_regen = 0.14,
        .ad = 4.25,
        .armor = 4.2,
        .mr = 2.05,
        .as_pct = 0.034,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .abilities = .{
        .{
            .name = "跳斩",
            .desc = "突进至目标单位或眼位，对敌方目标造成 65–225 (+100% 额外攻击) 物理伤害；突进期间可施法",
            .kind = .special,
            .style = .dash_strike,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 65,
            .dmg = 65,
            .dmg_per = 40,
            .dtype = .physical,
            .range = 700,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "强化",
            .desc = "重置普攻并强化 10 秒内下次普攻(+50 射程)或跳斩，附 50–190 (+60% 法强) 额外魔法伤害（对建筑减半）",
            .kind = .special,
            .style = .buff_haste,
            .cd = 7,
            .cd_per = 1,
            .mana = 30,
            .dmg = 50,
            .dmg_per = 35,
            .ap = 0.60,
            .dtype = .magic,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "反击风暴",
            .desc = "2 秒闪避非防御塔普攻且受英雄范围技伤降 25%；1 秒后可再施放或期满震击眩晕 1 秒并按闪避数增伤",
            .kind = .special,
            .style = .zone_magic,
            .cd = 17,
            .cd_per = 2,
            .mana = 50,
            .dmg = 40,
            .dmg_per = 30,
            .ap = 0.70,
            .dtype = .magic,
            .radius = 375,
            .windup = 0,
            .recover = 0,
            .cc = .stun,
            .cc_amt = 1,
            .cc_dur = 1.0,
        },
        .{
            .name = "宗师之威",
            .desc = "被动：每第 3 次普攻附魔伤（开启后每第 2 次）；主动：挥击造成魔伤，命中英雄获双抗与体型",
            .kind = .special,
            .style = .ult_burst,
            .cd = 110,
            .cd_per = 10,
            .mana = 100,
            .dmg = 100,
            .dmg_per = 75,
            .ap = 1.00,
            .dtype = .magic,
            .radius = 375,
            .windup = 0.25,
            .recover = 0.10,
        },
    },
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .dorans_blade, .boots, .trinity_force, .steelcaps, .sundered_sky, .steraks_gage, .deaths_dance, .botrk },
};

const q_range: f32 = 700;
const q_dash_speed: f32 = 1600;
const q_arc_h: f32 = 2.2;
const e_radius: f32 = 375;
const e_dur: f32 = 2.0;
const e_min_recast: f32 = 1.0;
const e_stun_dur: f32 = 1.0;
const e_aoe_mult: f32 = 0.75;
const r_radius: f32 = 375;
const r_dur: f32 = 8.0;
const base_hero_radius: f32 = 65.0;

// DynState layout:
// stacks: Relentless Assault stacks (0..8, 2s)
// u[0]: W empowered ready (0/1)
// u[1]: W rank snapshot (1..5)
// u[2]: E active dodge stance (0/1)
// u[3]: E rank snapshot (1..5)
// u[4]: E dodged attacks count (0..5)
// u[5]: R passive stacks (0..2)
// u[6]: Q dash in progress (0/1)
// f[0]: W remaining duration
// f[1]: E remaining duration
// f[2]: E elapsed duration
// f[3]: R passive stack timer
// f[4]: R active remaining duration
// f[5]: R active bonus armor
// f[6]: R active bonus MR
// f[7]: Master Angler river idle timer
// f[8]: Master Angler fish cycle timer
// f[9]: Q pending physical damage
// ent[0]: Q target unit (or .none for ward)

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn wBonusDmg(rank: u8, st: c.data.Stats) f32 {
    return 50.0 + 35.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.60 * st.ap;
}

fn rPassiveDmg(rank: u8, st: c.data.Stats) f32 {
    return 75.0 + 55.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.60 * st.ap;
}

fn rStackThreshold(d: *const c.kits.DynState) u8 {
    return if (d.f[4] > 0) 1 else 2;
}

const LeapTarget = struct {
    ent: Entity,
    pos: Vec2,
    is_enemy: bool,
};

fn findLeapTarget(g: *Game, e: Entity, cursor: ?Vec2) ?LeapTarget {
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    const ref = cursor orelse my_pos;

    var best: ?LeapTarget = null;
    var best_score: f32 = std.math.floatMax(f32);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        if (r.e.eql(e)) continue;
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure()) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const is_enemy = u.team != my_team;
        if (is_enemy and !g.aimable(r.e, my_team)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) > q_range + u.radius) continue;
        const score = if (cursor != null) p.dist(ref) else p.dist(my_pos);
        if (score < best_score) {
            best_score = score;
            best = .{ .ent = r.e, .pos = p, .is_enemy = is_enemy };
        }
    }

    for (g.wards.list) |w| {
        if (!w.active) continue;
        if (w.p.dist(my_pos) > q_range) continue;
        const score = if (cursor != null) w.p.dist(ref) else w.p.dist(my_pos);
        if (score < best_score) {
            best_score = score;
            best = .{ .ent = .none, .pos = w.p, .is_enemy = false };
        }
    }

    return best;
}

fn deliverQImpact(g: *Game, e: Entity, h: *c.comp.Hero, tgt: Entity, q_dmg: f32) void {
    const d = c.dyn(h);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const was_w = d.u[0] == 1;
    g.hit(.{
        .src = e,
        .dst = tgt,
        .amount = q_dmg,
        .dtype = .physical,
        .flags = .{ .ability = true },
        .style = .dash_strike,
    });
    if (was_w) {
        g.hit(.{
            .src = e,
            .dst = tgt,
            .amount = wBonusDmg(d.u[1], st),
            .dtype = .magic,
            .flags = .{ .ability = true },
            .style = .buff_haste,
        });
        d.u[0] = 0;
        d.f[0] = 0;
    }
    const my_pos = c.posOf(g, e);
    const t_pos = c.posOf(g, tgt);
    g.emit(.{ .area = .{ .p = t_pos, .dir = t_pos.sub(my_pos).angle(), .radius = 160.0, .a = &def.abilities[0], .src = e, .variant = if (was_w) 1 else 0 } });
    if (g.w.get(e, .order)) |ord| {
        if (g.aimable(tgt, c.teamOf(g, e))) ord.* = .{ .kind = .attack, .target = tgt };
    }
}

fn countDodgedAttacksThisTick(g: *Game, e: Entity) u8 {
    var dodged: u8 = 0;
    const my_team = c.teamOf(g, e);

    // Melee basic attacks that swung at Jax this tick (controlSystem sets anim = 1.0 on swing).
    var aq = g.w.query(&.{ .attack, .unit, .buffs });
    while (aq.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team == my_team or u.kind == .tower) continue;
        const at = r.get(.attack);
        if (at.proj_speed > 0 or !at.target.eql(e) or at.anim <= 0.999) continue;
        if (r.get(.buffs).has(.blind)) continue;
        dodged +|= 1;
    }

    // Ranged basic-attack projectiles that arrived at Jax this tick (queued for flush).
    for (g.w.dead.items) |pe| {
        const pr = g.w.get(pe, .proj) orelse continue;
        if (!pr.flags.basic or !pr.target.eql(e)) continue;
        if (g.w.get(pr.src, .unit)) |su| if (su.kind == .tower) continue;
        dodged +|= 1;
    }

    return dodged;
}

fn fireCounterStrike(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const rank = d.u[3];
    const dodges = @min(d.u[4], 5);
    d.u[2] = 0;
    d.u[4] = 0;
    d.f[1] = 0;
    d.f[2] = 0;
    g.fields.clearSlot(g, e, 2);

    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const mult = 1.0 + 0.20 * @as(f32, @floatFromInt(dodges));
    const base_dmg = 40.0 + 30.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.70 * st.ap;

    const targets = c.effect.queryCircle(g, e, team, pos, e_radius, .{});
    for (targets.slice()) |dst| {
        const thp = g.w.get(dst, .health) orelse continue;
        const dmg = (base_dmg + 0.03 * thp.max) * mult;
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = dmg,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .style = .zone_magic,
        });
        _ = c.effect.applyCc(g, e, dst, .stun, e_stun_dur, 1.0);
    }
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = e_radius, .a = &def.abilities[2], .src = e } });

    if (g.w.get(e, .order)) |ord| {
        if (ord.kind == .idle) {
            const reach_r = st.range + extraRange(h) + base_hero_radius;
            const ne = c.nearestEnemy(g, e, pos, reach_r);
            if (!ne.isNone()) ord.* = .{ .kind = .attack, .target = ne };
        }
    }
}

fn tickFishing(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const mpos = pos.mul(1.0 / c.game.map.unit_per_m);
    const in_river = c.game.map.terrain.water(mpos) < 0.0;
    const hp = g.w.get(e, .health) orelse return;
    const m = g.w.get(e, .mover) orelse return;
    const o = g.w.get(e, .order) orelse return;
    const at = g.w.get(e, .attack) orelse return;

    const out_of_combat = (g.time - hp.last_hit >= 10.0) and (h.aggro_until <= g.time);
    const idle = !m.moving and m.dash_t <= 0 and o.kind == .idle and h.cast.slot >= 4 and at.windup <= 0;

    if (!in_river or !out_of_combat or !idle) {
        d.f[7] = 0;
        d.f[8] = 0;
        return;
    }

    d.f[7] += c.dt;
    if (d.f[7] < 10.0) return;

    d.f[8] += c.dt;
    if (d.f[8] >= 15.0) {
        d.f[8] -= 15.0;
        const rare = g.prng.random().float(f32) < 0.05;
        const ap_gain: f32 = if (rare) 10.0 else 1.0;
        const gold_gain: f32 = if (rare) 10.0 else 1.0;
        g.giveGold(e, gold_gain, pos);
        if (g.w.get(e, .buffs)) |b| {
            b.add(.{ .kind = .stats, .stats = .{ .ap = ap_gain }, .time = 5.0 });
        }
    }
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.stacks.tick(c.dt);

    if (d.u[0] == 1) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.u[0] = 0;
            d.f[0] = 0;
        }
    }

    if (d.u[5] > 0) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            d.u[5] = 0;
            d.f[3] = 0;
        }
    }

    if (d.f[4] > 0) {
        d.f[4] -= c.dt;
        if (d.f[4] <= 0) {
            d.f[4] = 0;
            d.f[5] = 0;
            d.f[6] = 0;
            if (g.w.get(e, .unit)) |u| u.radius = base_hero_radius;
        }
    }

    if (d.u[6] == 1) {
        const m = g.w.get(e, .mover);
        if (m == null or m.?.dash_t <= 0) {
            d.u[6] = 0;
            const tgt = d.ent[0];
            d.ent[0] = .none;
            if (!tgt.isNone() and g.targetable(tgt, c.teamOf(g, e))) {
                const tr = if (g.w.get(tgt, .unit)) |tu| tu.radius else 0;
                if (c.posOf(g, e).dist(c.posOf(g, tgt)) <= 220.0 + tr) {
                    deliverQImpact(g, e, h, tgt, d.f[9]);
                }
            }
        }
    }

    if (d.u[2] == 1) {
        const dodged_now = countDodgedAttacksThisTick(g, e);
        if (dodged_now > 0) {
            d.u[4] = @min(5, d.u[4] +| dodged_now);
            g.fx(c.posOf(g, e), .{ .kind = .ring, .dur = 0.22, .radius = 125.0, .team = c.teamOf(g, e), .color = style.ui.mp });
        }
        d.f[2] += c.dt;
        d.f[1] -= c.dt;
        if (d.f[1] <= 0) fireCounterStrike(g, e, h);
    }

    tickFishing(g, e, h);
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.stacks.count > 0) {
        s.as_pct += @as(f32, @floatFromInt(d.stacks.count)) * c.effect.levelLerp(h.level, 0.05, 0.14);
    }
    if (d.f[4] > 0) {
        s.armor += d.f[5];
        s.mr += d.f[6];
    }
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).u[0] == 1) 50.0 else 0.0;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 65.0,
        1 => 30.0,
        2 => if (c.dynConst(h).u[2] == 1) 0.0 else 50.0 + 10.0 * @as(f32, @floatFromInt(h.rank[2] -| 1)),
        3 => 100.0,
        else => 0.0,
    };
}

pub fn canCastDuringDash(_: *const c.comp.Hero, _: u8) bool {
    return true;
}

pub fn onAbilityCast(g: *Game, e: Entity, _: *c.comp.Hero, slot: u8) void {
    if (slot == 3) {
        const pos = c.posOf(g, e);
        const team = c.teamOf(g, e);
        g.fx(pos, .{
            .kind = .telegraph_ring,
            .dur = def.abilities[3].windup,
            .radius = r_radius,
            .team = team,
            .color = style.gold,
        });
    }
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const c.comp.Hero) bool {
    const d = c.dynConst(h);
    return d.u[0] == 1 or (h.rank[3] > 0 and d.u[5] >= rStackThreshold(d));
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    var magic: f32 = 0;
    const w_ready = d.u[0] == 1;
    const r_ready = h.rank[3] > 0 and d.u[5] >= rStackThreshold(d);
    if (w_ready) magic += wBonusDmg(d.u[1], st);
    if (r_ready) magic += rPassiveDmg(h.rank[3], st);
    if (r_ready) {
        return .{ .magic_bonus = magic, .hit_style = .ult_burst, .instant = true, .vfx_slot = 3, .vfx_variant = 1 };
    }
    if (w_ready) {
        return .{ .magic_bonus = magic, .hit_style = .buff_haste, .instant = true, .vfx_slot = 1, .vfx_variant = 0 };
    }
    return .{ .magic_bonus = magic };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const is_struct = if (g.w.get(target, .unit)) |tu| tu.kind.structure() else false;

    _ = d.stacks.add(8, 2.0);

    const w_ready = d.u[0] == 1;
    const r_ready = h.rank[3] > 0 and d.u[5] >= rStackThreshold(d);
    if (w_ready and r_ready) {
        const mp = c.posOf(g, e);
        const tp = c.posOf(g, target);
        g.emit(.{ .area = .{ .p = mp, .dir = tp.sub(mp).angle(), .radius = tp.dist(mp), .a = &def.abilities[1], .src = e, .variant = 0 } });
    }

    if (w_ready) {
        if (is_struct) {
            g.hit(.{
                .src = e,
                .dst = target,
                .amount = wBonusDmg(d.u[1], st) * 0.5,
                .dtype = .magic,
                .flags = .{ .proc = true },
                .style = .buff_haste,
            });
        }
        d.u[0] = 0;
        d.f[0] = 0;
    }

    if (h.rank[3] > 0) {
        if (d.u[5] >= rStackThreshold(d)) {
            if (is_struct) {
                g.hit(.{
                    .src = e,
                    .dst = target,
                    .amount = rPassiveDmg(h.rank[3], st) * 0.5,
                    .dtype = .magic,
                    .flags = .{ .proc = true },
                    .style = .ult_burst,
                });
            }
            d.u[5] = 0;
            d.f[3] = 0;
        } else {
            d.u[5] = @min(2, d.u[5] + 1);
            d.f[3] = 2.0;
        }
    }
}

pub fn blocksDamage(g: *const Game, dst: Entity, h: *const c.comp.Hero, src: Entity) bool {
    const d = c.dynConst(h);
    if (d.u[2] == 0) return false;
    if (g.w.get(src, .unit)) |su| if (su.kind == .tower) return false;

    var has_basic = false;
    var has_ability = false;
    for (g.damage.items) |ev| {
        if (ev.src.eql(src) and ev.dst.eql(dst)) {
            if (ev.flags.basic) has_basic = true;
            if (ev.flags.ability) has_ability = true;
        }
    }
    return has_basic and !has_ability;
}

fn isAoeStyle(g: *const Game, src: Entity, st: c.data.Style) bool {
    const sh = g.w.get(src, .hero) orelse return false;
    const hd = c.data.hero(sh.kind);
    for (hd.abilities) |a| {
        if (a.style == st) {
            return a.kind == .cone or a.kind == .nova or a.kind == .zone or
                a.explode > 0 or a.pierce or
                (a.kind == .dash and a.radius > 0) or
                (a.kind == .special and a.radius > 0);
        }
    }
    if (hd.alt_abilities) |alts| {
        for (alts) |a| {
            if (a.style == st) {
                return a.kind == .cone or a.kind == .nova or a.kind == .zone or
                    a.explode > 0 or a.pierce or
                    (a.kind == .dash and a.radius > 0) or
                    (a.kind == .special and a.radius > 0);
            }
        }
    }
    return false;
}

pub fn damageMult(g: *const Game, dst: Entity, h: *const c.comp.Hero, _: c.data.DamageType) f32 {
    const d = c.dynConst(h);
    if (d.u[2] == 0) return 1.0;

    for (g.damage.items) |ev| {
        if (!ev.dst.eql(dst) or !ev.flags.ability) continue;
        if (!g.w.has(ev.src, .hero)) continue;
        if (ev.style == null or isAoeStyle(g, ev.src, ev.style.?)) return e_aoe_mult;
        for (g.events.items) |ge| {
            if (ge == .area and ge.area.src.eql(ev.src)) return e_aoe_mult;
        }
    }
    return 1.0;
}

pub fn onDeath(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[2] = 0;
    d.u[6] = 0;
    d.f[4] = 0;
    d.f[5] = 0;
    d.f[6] = 0;
    g.fields.clearSlot(g, e, 2);
    if (g.w.get(e, .unit)) |u| u.radius = base_hero_radius;
}

pub fn canCast(g: *Game, e: Entity, _: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 0) return findLeapTarget(g, e, cursor) != null;
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, _: Vec2) bool {
    if (slot != 2) return false;
    const d = c.dyn(h);
    if (d.u[2] == 0) return false;
    if (d.f[2] >= e_min_recast) fireCounterStrike(g, e, h);
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const rank = ctx.spell.rank;

    switch (ctx.spell.origin_slot) {
        0 => {
            const lt = findLeapTarget(g, e, ctx.cursor) orelse return;
            const q_dmg = 65.0 + 40.0 * @as(f32, @floatFromInt(rank -| 1)) + bonusAd(h, ctx.stats);
            const my_pos = c.posOf(g, e);
            if (lt.pos.dist(my_pos) <= 80.0) {
                if (lt.is_enemy and !lt.ent.isNone() and g.targetable(lt.ent, c.teamOf(g, e))) {
                    deliverQImpact(g, e, h, lt.ent, q_dmg);
                }
                return;
            }
            if (c.effect.dashUnit(g, e, .{
                .cursor = lt.pos,
                .range = q_range,
                .speed = q_dash_speed,
                .slot = 0,
                .wall_mode = .cross_if_landable,
                .arc_h = q_arc_h,
            })) {
                d.u[6] = 1;
                d.ent[0] = if (lt.is_enemy) lt.ent else .none;
                d.pt[0] = lt.pos;
                d.f[9] = q_dmg;
            }
        },
        1 => {
            d.u[0] = 1;
            d.u[1] = rank;
            d.f[0] = 10.0;
            if (g.w.get(e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        2 => {
            d.u[2] = 1;
            d.u[3] = rank;
            d.u[4] = 0;
            d.f[1] = e_dur;
            d.f[2] = 0.0;
            g.fields.clearSlot(g, e, 2);
            const pos = c.posOf(g, e);
            const team = c.teamOf(g, e);
            if (g.fields.spawnGroundZone(e, team, pos, e_radius, e_dur, 0, 0, .magic)) |fi| {
                g.fields.list[fi].follow_owner = true;
                g.fields.list[fi].slot = 2;
            }
        },
        3 => {
            const pos = c.posOf(g, e);
            const team = c.teamOf(g, e);
            const r_dmg = 100.0 + 75.0 * @as(f32, @floatFromInt(rank -| 1)) + 1.00 * ctx.stats.ap;
            const targets = c.effect.queryCircle(g, e, team, pos, r_radius, .{});
            var hero_hits: u8 = 0;
            for (targets.slice()) |dst| {
                g.hit(.{
                    .src = e,
                    .dst = dst,
                    .amount = r_dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .style = .ult_burst,
                });
                if (g.w.get(dst, .unit)) |tu| if (tu.kind == .hero) {
                    hero_hits += 1;
                };
            }
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_radius, .a = ctx.spell.def, .src = e } });

            d.f[4] = r_dur;
            if (hero_hits >= 1) {
                const bad = bonusAd(h, ctx.stats);
                const base_ar = 45.0 + 15.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.40 * bad;
                const extra_ar = 15.0 + 5.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.10 * bad;
                const total_ar = base_ar + extra_ar * @as(f32, @floatFromInt(hero_hits - 1));
                d.f[5] = total_ar;
                d.f[6] = total_ar * 0.60;
            } else {
                d.f[5] = 0;
                d.f[6] = 0;
            }
            if (g.w.get(e, .unit)) |u| u.radius = base_hero_radius * 1.10;
        },
        else => {},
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
    _ = a;
    _ = vel;
    const d = c.dynConst(h);
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist > st.range + 50.0 and dist <= q_range) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (dist <= st.range + 120.0) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => {
            if (d.u[2] == 0 and dist <= e_radius + 40.0) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
                return true;
            }
            if (d.u[2] == 1 and d.f[2] >= e_min_recast and dist <= e_radius and (dist > 300.0 or ehp.hp < ehp.max * 0.35)) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
                return true;
            }
        },
        3 => if (dist <= r_radius and (my_hp.hp < my_hp.max * 0.85 or ehp.hp < ehp.max * 0.65)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        else => {},
    }
    return false;
}

fn prepEnemyDummy(g: *Game, foe: Entity) void {
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(foe, .hero).?.mp = g.w.get(foe, .stats).?.mp;
}

test "jax P stacks attack speed up to 8 and decays after 2s" {
    const g = try c.testDuel(.jax);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    prepEnemyDummy(g, foe);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const base_as = g.w.get(p, .stats).?.as_pct;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 7.0);
    g.command(p, .stop);
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    try std.testing.expectEqual(@as(u8, 8), h.kit.dyn.stacks.count);
    const stacked_as = g.w.get(p, .stats).?.as_pct;
    try std.testing.expect(stacked_as >= base_as + 1.10);

    c.runSim(g, 2.2);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.stacks.count);
}

test "jax Q leaps to enemy or ward and deals physical damage" {
    const g = try c.testDuel(.jax);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    prepEnemyDummy(g, foe);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6900, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    g.tick();
    try std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 1.5);
    var saw_q_area = false;
    for (0..30) |_| {
        g.tick();
        for (g.events.items) |ev| {
            if (ev == .area and ev.area.src.eql(p) and ev.area.a == &def.abilities[0]) saw_q_area = true;
        }
    }
    g.command(p, .stop);

    try std.testing.expect(saw_q_area);
    try std.testing.expect(c.posOf(g, p).dist(c.posOf(g, foe)) < 160);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);

    // Ward leap.
    g.w.get(p, .hero).?.cd[0] = 0;
    g.command(p, .{ .place_ward = .{ .x = 7350, .y = 7000 } });
    g.tick();
    const before_ward = c.posOf(g, p).x;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7350, .y = 7000 } } });
    c.runSim(g, 0.45);
    try std.testing.expect(c.posOf(g, p).x > before_ward + 200);
}

test "jax W grants +50 range, resets attack timer, and empowers Q or basic attack" {
    const g = try c.testDuel(.jax);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    prepEnemyDummy(g, foe);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    // Put attack on cooldown, then W resets it and adds +50 range.
    g.w.get(p, .attack).?.cd = 1.0;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    try std.testing.expect(g.w.get(p, .attack).?.cd <= 0);
    try std.testing.expectEqual(@as(f32, 50), extraRange(g.w.get(p, .hero).?));
    const w_mod = modifyBasicAttack(g, p, g.w.get(p, .hero).?, foe);
    try std.testing.expect(w_mod.instant);
    try std.testing.expectEqual(@as(u8, 1), w_mod.vfx_slot);
    try std.testing.expectEqual(c.data.Style.buff_haste, w_mod.hit_style.?);

    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    c.runSim(g, 0.05);

    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 150);
    try std.testing.expectEqual(@as(u8, 0), g.w.get(p, .hero).?.kit.dyn.u[0]);
}

test "jax E dodges basic attacks, reduces AoE damage, and stuns on recast" {
    const g = try c.testDuel(.jax);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    prepEnemyDummy(g, foe);
    for (0..5) |_| g.command(foe, .{ .level = 0 });
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    // Measure AoE ability damage without E, then with E active (25% reduced).
    const hp_before_no_e = g.w.get(p, .health).?.hp;
    g.command(foe, .{ .cast = .{ .slot = 0, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.70);
    const dmg_no_e = hp_before_no_e - g.w.get(p, .health).?.hp;
    try std.testing.expect(dmg_no_e > 50);

    g.w.get(foe, .hero).?.cd[0] = 0;
    g.w.get(foe, .hero).?.mp = g.w.get(foe, .stats).?.mp;
    const hp_before_e = g.w.get(p, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    g.command(foe, .{ .cast = .{ .slot = 0, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    var saw_e_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 2 and f.owner.eql(p) and f.follow_owner) saw_e_field = true;
    }
    try std.testing.expect(saw_e_field);
    c.runSim(g, 0.45);
    const dmg_with_e = hp_before_e - g.w.get(p, .health).?.hp;
    try std.testing.expect(dmg_with_e < dmg_no_e * 0.85);

    // Dodge incoming basic attacks while E continues, then recast at >= 1s.
    c.runSim(g, 0.25);
    const hp_before_dodge = g.w.get(p, .health).?.hp;
    g.command(foe, .{ .attack = p });
    c.runSim(g, 0.55);
    g.command(foe, .stop);

    try std.testing.expect(g.w.get(p, .health).?.hp >= hp_before_dodge - 1);
    try std.testing.expect(g.w.get(p, .hero).?.kit.dyn.u[4] >= 1);

    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 2 and f.owner.eql(p)) {
            return error.UnexpectedEFieldAfterDetonation;
        }
    }
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0 - 100);
}

test "jax R grants armor/MR on champion hit and passive triggers every 3rd or 2nd hit" {
    const g = try c.testDuel(.jax);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    prepEnemyDummy(g, foe);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const ar0 = g.w.get(p, .stats).?.armor;
    const mr0 = g.w.get(p, .stats).?.mr;
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    g.tick();
    var saw_r_tele = false;
    var fq_r = g.w.query(&.{ .fx });
    while (fq_r.next()) |r| if (r.get(.fx).kind == .telegraph_ring and r.get(.fx).radius == r_radius) {
        saw_r_tele = true;
    };
    try std.testing.expect(saw_r_tele);
    c.runSim(g, 0.45);

    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0 - 100);
    try std.testing.expect(g.w.get(p, .stats).?.armor >= ar0 + 70);
    try std.testing.expect(g.w.get(p, .stats).?.mr >= mr0 + 40);

    // During R active, passive triggers every 2nd basic attack (1st builds 1 stack, 2nd procs & resets to 0).
    const h = g.w.get(p, .hero).?;
    try std.testing.expectEqual(@as(u8, 1), rStackThreshold(&h.kit.dyn));
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[5]);
    const r_mod = modifyBasicAttack(g, p, h, foe);
    try std.testing.expect(r_mod.instant);
    try std.testing.expectEqual(@as(u8, 3), r_mod.vfx_slot);
    try std.testing.expectEqual(@as(u8, 1), r_mod.vfx_variant);

    const hp_before_proc = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 1.3);
    g.command(p, .stop);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[5]);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_proc - 100);
}
