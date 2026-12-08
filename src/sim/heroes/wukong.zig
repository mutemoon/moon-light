//! 悟空 (Wukong) — 齐天大圣：分身隐身、突进破甲、旋风击飞的近战战士。
const c = @import("common.zig");

const dyn = c.dyn;
const dynConst = c.dynConst;

// DynState slot layout:
// f[0]: Q empowered basic-attack window (s)
// f[1]: R Cyclone spin remaining duration (s)
// f[2]: R spin tick accumulator (s)
// f[3]: E attack-speed buff visual window (s)
// u[0]: primed Q rank (1..5)
// u[1]: R hit stacks for move speed (0..10, +5% each, max +50%)
// u[2]: E dash pending impact flag (1 = active)
// u[3]: E rank (1..5)
// u[4]: W clone active flag (1 = alive, emits vanish burst on expire)
// ent[0]: E primary target entity
// ent[1..2]: E nimbus clone entities (during dash)
// pt[0]: E destination point
// pt[1]: W clone last known position

const passive_bonus_range: f32 = 125;
const passive_shred_dur: f32 = 3.0;
const q_buff_dur: f32 = 5.0;
const q_shred_dur: f32 = 3.0;
const w_clone_dur: f32 = 2.0;
const w_clone_tag: u8 = 1;
const e_clone_tag: u8 = 2;
const e_splash_radius: f32 = 260;
const e_max_targets: u8 = 4;
const e_dash_speed: f32 = 1550;
const r_spin_dur: f32 = 2.0;
const r_recast_win: f32 = 8.0;
const r_radius: f32 = 325;
const r_tick_interval: f32 = 0.25;
const r_knockup_dur: f32 = 0.75;
const r_max_ms_stacks: u8 = 10;

const shred_tag_passive_min: f32 = 1.0;
const shred_tag_passive_max: f32 = 3.0;
const shred_tag_q: f32 = 10.0;

pub const def: c.data.HeroDef = .{
    .name = "悟空",
    .title = "齐天大圣",
    .role = "近战 · 战士",
    .lore = "金箍镇海，筋斗穿云；千变万化间真假难辨。",
    .passive = .{ "旗开得胜", "攻击获得 +125 射程、4-10% 目标当前生命物理伤，并可叠加削减 10-25% 护甲（3 秒）" },
    .base = .{ .hp = 610, .mp = 0, .hp_regen = 1.6, .mp_regen = 0, .ad = 68, .armor = 34, .mr = 32, .attack_speed = 0.71, .ms = 345, .range = 175 },
    .per = .{ .hp = 100, .mp = 0, .hp_regen = 0.14, .mp_regen = 0, .ad = 4.5, .armor = 4.5, .mr = 2.0, .as_pct = 0.03 },
    .projectile_speed = 0,
    .visual_base = .brawl,
    .resource = .none,
    .abilities = .{
        .{
            .style = .arc_slash,
            .windup = 0,
            .recover = 0,
            .name = "粉碎打击",
            .desc = "重置普攻，下次攻击造成额外物理伤害并削减目标 20-30%（+5%/100 攻击）护甲 3 秒",
            .kind = .special,
            .cd = 9,
            .cd_per = 1,
            .mana = 0,
            .dmg = 60,
            .dmg_per = 25,
            .ad = 0.9,
            .range = 300,
            .radius = 300,
        },
        .{
            .style = .buff_haste,
            .windup = 0,
            .recover = 0.08,
            .name = "金蝉脱壳",
            .desc = "隐身并向目标方向跳跃 100-350 码（可穿墙），原地留下攻击敌人的分身（持续 2 秒）",
            .kind = .special,
            .cd = 20,
            .cd_per = 2,
            .mana = 0,
            .range = 350,
            .radius = 350,
            .speed = 1600,
        },
        .{
            .style = .dash_strike,
            .windup = 0,
            .recover = 0.08,
            .name = "腾云突击",
            .desc = "突进至目标（含小兵/眼位/友军），对至多 4 名敌人造成伤害并获 40-60% 攻速 4 秒",
            .kind = .special,
            .cd = 8,
            .cd_per = 1,
            .mana = 0,
            .dmg = 75,
            .dmg_per = 40,
            .ad = 0.6,
            .range = 650,
            .radius = 260,
            .speed = e_dash_speed,
            .buff_dur = 4.0,
        },
        .{
            .style = .ult_control,
            .windup = 0,
            .recover = 0,
            .name = "旋风",
            .desc = "伸展金箍棒旋转 2 秒（8 秒内可再施放一次），击飞周围敌人 0.75 秒并随命中叠至多 50% 移速",
            .kind = .special,
            .cd = 120,
            .cd_per = 20,
            .mana = 0,
            .dmg = 20,
            .dmg_per = 15,
            .ad = 0.12,
            .radius = r_radius,
            .cc = .knockup,
            .cc_amt = 1,
            .cc_dur = 0.75,
        },
    },
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .boots, .trinity_force, .steelcaps, .black_cleaver, .sundered_sky, .deaths_dance, .steraks_gage },
};

fn passiveShredFrac(level: u8) f32 {
    const tier: u8 = @min(3, (level -| 1) / 5);
    return 0.10 + 0.05 * @as(f32, @floatFromInt(tier));
}

fn passiveCurrentHpPct(level: u8) f32 {
    return c.effect.levelLerp(level, 0.04, 0.10);
}

fn qBonusDamage(rank: u8, st: c.data.Stats) f32 {
    const r: f32 = @floatFromInt(@max(1, rank) - 1);
    return 60.0 + 25.0 * r + (0.9 + 0.1 * r) * st.ad;
}

fn qShredFrac(rank: u8, st: c.data.Stats) f32 {
    const r: f32 = @floatFromInt(@max(1, rank) - 1);
    return @min(0.65, 0.20 + 0.025 * r + 0.05 * (st.ad / 100.0));
}

fn eDamage(rank: u8, st: c.data.Stats) f32 {
    const r: f32 = @floatFromInt(@max(1, rank) - 1);
    return 75.0 + 40.0 * r + (0.6 + 0.1 * r) * st.ad;
}

fn rTickDamage(rank: u8, st: c.data.Stats) f32 {
    const r: f32 = @floatFromInt(@max(1, rank) - 1);
    return 20.0 + 15.0 * r + (0.12 + 0.03 * r) * st.ad;
}

fn setArmorShredBuff(b: *c.comp.Buffs, dst_st: *c.data.Stats, src: c.Entity, existing: ?*c.comp.Buff, tag_val: f32, pct: f32, dur: f32) void {
    if (existing) |x| {
        const base_armor = @max(0.0, dst_st.armor - x.stats.armor);
        const delta = -(base_armor * pct);
        x.value = tag_val;
        x.time = dur;
        x.stats.armor = delta;
        dst_st.armor = @max(0.0, base_armor + delta);
    } else {
        const delta = -(dst_st.armor * pct);
        b.add(.{
            .kind = .stats,
            .value = tag_val,
            .time = dur,
            .stats = .{ .armor = delta },
            .src = src,
        });
        dst_st.armor = @max(0.0, dst_st.armor + delta);
    }
}

fn applyPassiveShred(g: *c.Game, src: c.Entity, dst: c.Entity, level: u8) void {
    const b = g.w.get(dst, .buffs) orelse return;
    const dst_st = g.w.get(dst, .stats) orelse return;
    const base_pct = passiveShredFrac(level);
    const max_pct = @min(0.45, base_pct + 0.10);

    var found: ?*c.comp.Buff = null;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value >= shred_tag_passive_min and x.value <= shred_tag_passive_max) {
            found = x;
            break;
        }
    }

    const stacks = if (found) |x| @min(3.0, x.value + 1.0) else 1.0;
    const pct = @min(max_pct, base_pct + 0.05 * (stacks - 1.0));
    setArmorShredBuff(b, dst_st, src, found, stacks, pct, passive_shred_dur);
}

fn applyQShred(g: *c.Game, src: c.Entity, dst: c.Entity, rank: u8, st: c.data.Stats) void {
    const b = g.w.get(dst, .buffs) orelse return;
    const dst_st = g.w.get(dst, .stats) orelse return;
    const pct = qShredFrac(rank, st);

    var found: ?*c.comp.Buff = null;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == shred_tag_q) {
            found = x;
            break;
        }
    }
    setArmorShredBuff(b, dst_st, src, found, shred_tag_q, pct, q_shred_dur);
}

fn applyPassiveOnTarget(g: *c.Game, src: c.Entity, dst: c.Entity, level: u8, dmg_scale: f32) void {
    if (g.aliveUnit(dst) == null) return;
    const tu = g.w.get(dst, .unit) orelse return;
    if (tu.kind.structure()) return;
    if (g.w.get(dst, .health)) |thp| {
        const extra = thp.hp * passiveCurrentHpPct(level) * dmg_scale;
        if (extra > 0) {
            g.hit(.{ .src = src, .dst = dst, .amount = extra, .dtype = .physical, .flags = .{ .basic = true, .proc = true } });
        }
    }
    applyPassiveShred(g, src, dst, level);
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    _ = h;
    return passive_bonus_range;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = dynConst(h);
    if (d.f[1] > 0 and d.u[1] > 0) {
        const stacks = @min(r_max_ms_stacks, d.u[1]);
        s.ms *= 1.0 + 0.05 * @as(f32, @floatFromInt(stacks));
    }
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return dynConst(h).f[0] > 0;
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    const d = dyn(h);
    const st = if (g.w.get(e, .stats)) |sp| sp.* else c.data.Stats{};
    var mod: c.kit_api.BasicAttackMod = .{};
    if (d.f[0] > 0) {
        mod.bonus = qBonusDamage(d.u[0], st);
        mod.hit_style = .arc_slash;
    }
    if (g.w.get(target, .unit)) |tu| if (!tu.kind.structure()) {
        if (g.w.get(target, .health)) |thp| {
            mod.extra_phys = thp.hp * passiveCurrentHpPct(h.level);
        }
    };
    return mod;
}

pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = dyn(h);
    if (g.w.get(e, .buffs)) |b| b.remove(.stealth);
    if (g.w.get(e, .unit)) |u| u.stealth = .none;

    if (g.w.get(target, .unit)) |tu| if (!tu.kind.structure()) {
        applyPassiveShred(g, e, target, h.level);
        if (d.f[0] > 0) {
            const st = g.w.get(e, .stats).?.*;
            applyQShred(g, e, target, d.u[0], st);
        }
    };
    if (d.f[0] > 0) {
        if (g.w.get(target, .pos)) |tpos| {
            const my_p = c.posOf(g, e);
            g.emit(.{ .area = .{ .p = tpos.p, .dir = c.dirTo(my_p, tpos.p).angle(), .radius = 160, .a = &def.abilities[0], .src = e } });
        }
    }
    d.f[0] = 0;
}

pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    _ = h;
    if (slot == 1) return;
    if (g.w.get(e, .buffs)) |b| b.remove(.stealth);
    if (g.w.get(e, .unit)) |u| u.stealth = .none;
}

pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, cursor: ?c.Vec2) bool {
    _ = g;
    _ = e;
    _ = slot;
    _ = cursor;
    return dynConst(h).f[1] <= 0;
}

pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    _ = cursor;
    const d = dyn(h);
    if (slot == 3 and d.recast.active() and d.f[1] <= 0 and h.cd[3] <= 0 and h.cast_lock <= 0 and h.rank[3] > 0) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
        _ = d.recast.advance(0);
        const st = g.w.get(e, .stats).?.*;
        const full_cd = def.abilities[3].cooldown(@max(1, h.rank[3]), st);
        h.cd[3] = full_cd;
        h.cd_max[3] = @max(1.0, full_cd);
        const pos = g.w.get(e, .pos) orelse return false;
        g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = pos.p, .dir = pos.face, .a = &def.abilities[3] } });
        startCyclone(g, e, h);
        return true;
    }
    return false;
}

fn findETarget(g: *c.Game, e: c.Entity, team: u8, from: c.Vec2, cursor: c.Vec2, range: f32) struct { dst: c.Entity, point: c.Vec2, is_enemy: bool } {
    var best_e: c.Entity = .none;
    var best_d: f32 = 300;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(from) - tu.radius > range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best_e = r.e;
        }
    }
    if (!best_e.isNone()) return .{ .dst = best_e, .point = c.posOf(g, best_e), .is_enemy = true };

    best_d = 260;
    var q2 = g.w.query(&.{ .unit, .pos, .health });
    while (q2.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive or tu.team != team or tu.kind.structure() or r.e.eql(e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(from) - tu.radius > range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best_e = r.e;
        }
    }
    if (!best_e.isNone()) return .{ .dst = best_e, .point = c.posOf(g, best_e), .is_enemy = false };

    var ward_best: ?c.Vec2 = null;
    var ward_d: f32 = 260;
    for (g.wards.list) |w| {
        if (!w.active) continue;
        if (w.p.dist(from) > range) continue;
        const cd = w.p.dist(cursor);
        if (cd < ward_d) {
            ward_d = cd;
            ward_best = w.p;
        }
    }
    if (ward_best) |wp| return .{ .dst = .none, .point = wp, .is_enemy = false };

    const delta = cursor.sub(from);
    const l = @min(delta.len(), range);
    return .{ .dst = .none, .point = from.add(delta.norm().mul(l)), .is_enemy = false };
}

fn deliverEImpact(g: *c.Game, e: c.Entity, h: *c.comp.Hero, rank: u8, primary: c.Entity) void {
    const st = g.w.get(e, .stats) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const p = c.posOf(g, e);
    const a = &c.data.hero(h.kind).abilities[2];
    const dmg = eDamage(rank, st.*);

    var hit_count: u8 = 0;
    var hit_list: [e_max_targets]c.Entity = @splat(.none);

    if (!primary.isNone() and g.targetable(primary, u.team) and !c.kits.realmIsolated(g, e, primary)) {
        const pp = c.posOf(g, primary);
        if (pp.dist(p) <= e_splash_radius + 100) {
            g.hit(.{ .src = e, .dst = primary, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
            hit_list[hit_count] = primary;
            hit_count += 1;
        }
    }

    const targets = c.effect.queryCircle(g, e, u.team, p, e_splash_radius, .{});
    for (targets.slice()) |dst| {
        if (hit_count >= e_max_targets) break;
        const already = for (hit_list[0..hit_count]) |prev| {
            if (prev.eql(dst)) break true;
        } else false;
        if (already) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .dash_strike });
        hit_list[hit_count] = dst;
        hit_count += 1;
    }

    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = e_splash_radius, .a = a, .src = e } });
}

fn cyclonePulse(g: *c.Game, e: c.Entity, h: *c.comp.Hero, is_initial: bool) void {
    const st = g.w.get(e, .stats) orelse return;
    const u = g.w.get(e, .unit) orelse return;
    const p = c.posOf(g, e);
    const rank = @max(1, h.rank[3]);
    const a = &c.data.hero(h.kind).abilities[3];
    const dmg = rTickDamage(rank, st.*);

    const targets = c.effect.queryCircle(g, e, u.team, p, a.radius, .{});
    const d = dyn(h);
    for (targets.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = .ult_control });
        const seen = for (d.ent) |prev| {
            if (prev.eql(dst)) break true;
        } else false;
        if (!seen) {
            var recorded = false;
            for (&d.ent) |*slot_e| {
                if (slot_e.isNone()) {
                    slot_e.* = dst;
                    recorded = true;
                    break;
                }
            }
            if (is_initial or recorded) {
                _ = c.effect.applyCc(g, e, dst, .knockup, r_knockup_dur, 1);
            }
        }
        if (d.u[1] < r_max_ms_stacks) d.u[1] += 1;
    }
    if (is_initial) {
        g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = a.radius, .a = a, .src = e } });
    }
}

fn startCyclone(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = dyn(h);
    d.f[1] = r_spin_dur;
    d.f[2] = 0;
    d.u[1] = 0;
    d.u[2] = 0;
    d.ent = @splat(.none);
    cyclonePulse(g, e, h, true);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = dyn(h);
    const rank = @max(1, ctx.spell.rank);
    const u = g.w.get(e, .unit) orelse return;
    const pos = g.w.get(e, .pos) orelse return;
    const b = g.w.get(e, .buffs) orelse return;

    switch (ctx.slot) {
        0 => { // Q: Crushing Blow
            d.f[0] = q_buff_dur;
            d.u[0] = rank;
            if (g.w.get(e, .attack)) |at| {
                at.cd = 0;
                at.windup = 0;
            }
        },
        1 => { // W: Warrior Trickster
            const start_p = pos.p;
            const clone_ratio = 0.20 + 0.05 * @as(f32, @floatFromInt(rank - 1));
            const invis_dur = 1.5 + 0.5 * @as(f32, @floatFromInt(rank - 1));
            const atk_spd = ctx.stats.attack_speed * (1.0 + ctx.stats.as_pct);

            _ = c.summon.spawn(g, .{
                .owner = e,
                .team = u.team,
                .kind = .clone,
                .p = start_p,
                .hp = @max(200.0, ctx.stats.hp * 0.5),
                .ad = @max(1.0, ctx.stats.ad * clone_ratio),
                .armor = ctx.stats.armor,
                .mr = ctx.stats.mr,
                .ms = 0,
                .range = ctx.stats.range + passive_bonus_range,
                .attack_speed = atk_spd,
                .radius = u.radius,
                .ttl = w_clone_dur,
                .leash = 2500,
                .tag = w_clone_tag,
            });
            d.u[4] = 1;
            d.pt[1] = start_p;

            _ = c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = 350,
                .min_dist = 100,
                .speed = 1600,
                .wall_mode = .cross_if_landable,
                .arc_h = 0.12,
            });

            u.reveal = 0;
            u.stealth = .invisible;
            b.add(.{ .kind = .stealth, .value = 1, .time = invis_dur });
        },
        2 => { // E: Nimbus Strike
            const tgt = findETarget(g, e, u.team, pos.p, ctx.cursor, 650);
            const as_bonus = 0.40 + 0.05 * @as(f32, @floatFromInt(rank - 1));
            b.add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = 4.0 });
            d.f[3] = 4.0;

            d.ent[1] = .none;
            d.ent[2] = .none;
            const sec_targets = c.effect.queryCircle(g, e, u.team, tgt.point, 300, .{ .exclude = tgt.dst });
            const main_dir = c.dirTo(pos.p, tgt.point);
            const main_perp = c.Vec2.init(-main_dir.y, main_dir.x);
            var clone_idx: usize = 0;
            for (sec_targets.slice()) |sec_e| {
                if (clone_idx >= 2) break;
                const sec_p = c.posOf(g, sec_e);
                const side_dot = sec_p.sub(tgt.point).dot(main_perp);
                const side_sign: f32 = if (side_dot > 1.0) 1.0 else if (side_dot < -1.0) -1.0 else if (clone_idx == 0) 1.0 else -1.0;
                const cand_start = pos.p.add(main_perp.mul(95.0 * side_sign));
                const clone_start = if (g.nav.walkable(cand_start)) cand_start else pos.p;
                const clone_dur = @max(clone_start.dist(sec_p) / e_dash_speed, c.dt);
                const ce = c.summon.spawn(g, .{
                    .owner = e,
                    .team = u.team,
                    .kind = .clone,
                    .p = clone_start,
                    .hp = 200,
                    .ad = 0,
                    .ms = @max(1.0, ctx.stats.ms),
                    .range = 0,
                    .attack_speed = 0.1,
                    .radius = u.radius,
                    .ttl = clone_dur + 0.05,
                    .leash = 2500,
                    .untargetable = true,
                    .tag = e_clone_tag,
                });
                if (c.effect.dashUnit(g, ce, .{
                    .cursor = sec_p,
                    .range = 750,
                    .speed = e_dash_speed,
                    .wall_mode = .cross_if_landable,
                    .arc_h = 0.20,
                })) {
                    d.ent[1 + clone_idx] = ce;
                    clone_idx += 1;
                }
            }

            const dashed = c.effect.dashUnit(g, e, .{
                .cursor = tgt.point,
                .range = 650,
                .speed = e_dash_speed,
                .wall_mode = .cross_if_landable,
                .arc_h = 0.20,
            });
            if (dashed) {
                d.u[2] = 1;
                d.u[3] = rank;
                d.ent[0] = tgt.dst;
                d.pt[0] = tgt.point;
            } else {
                deliverEImpact(g, e, h, rank, tgt.dst);
            }
        },
        3 => { // R: Cyclone (2.0s spin + 1 recast within 8s)
            startCyclone(g, e, h);
            const full_cd = ctx.spell.def.cooldown(rank, ctx.stats);
            d.recast.arm(full_cd, r_recast_win, 2);
            h.cd[3] = 0.5;
            h.cd_max[3] = @max(1.0, full_cd);
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const d = dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const b = g.w.get(e, .buffs) orelse return;

    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - c.dt);
    if (d.f[3] > 0) d.f[3] = @max(0.0, d.f[3] - c.dt);

    if (b.has(.stealth)) {
        u.stealth = .invisible;
    } else if (u.stealth == .invisible) {
        u.stealth = .none;
    }

    // Clone attacks trigger Wukong's passive (scaled by clone ratio) + armor shred; emit vanish puff on expiry.
    if (c.summon.findOwned(g, e, w_clone_tag)) |clone_e| {
        d.pt[1] = c.posOf(g, clone_e);
        if (g.w.get(clone_e, .attack)) |cat| {
            if (cat.anim >= 0.99 and !cat.target.isNone()) {
                const clone_rank = @max(1, h.rank[1]);
                const ratio = 0.20 + 0.05 * @as(f32, @floatFromInt(clone_rank - 1));
                applyPassiveOnTarget(g, e, cat.target, h.level, ratio);
            }
        }
    } else if (d.u[4] == 1) {
        d.u[4] = 0;
        g.emit(.{ .area = .{ .p = d.pt[1], .dir = 0, .radius = 120, .a = &def.abilities[1], .src = e } });
    }

    if (d.u[2] == 1) {
        const m = g.w.get(e, .mover);
        if (m == null or m.?.dash_t <= 0) {
            d.u[2] = 0;
            deliverEImpact(g, e, h, d.u[3], d.ent[0]);
            d.ent[0] = .none;
        }
    }
    if (d.f[1] <= 0) {
        for (1..3) |ci| {
            const ce = d.ent[ci];
            if (ce.isNone()) continue;
            if (g.aliveUnit(ce) == null) {
                d.ent[ci] = .none;
                continue;
            }
            const cm = g.w.get(ce, .mover);
            if (cm == null or cm.?.dash_t <= 0) {
                g.emit(.{ .area = .{ .p = c.posOf(g, ce), .dir = 0, .radius = 130, .a = &def.abilities[2], .src = e, .variant = 1 } });
                if (g.w.get(ce, .summon)) |cs| cs.ttl = @min(cs.ttl, 0.03);
                d.ent[ci] = .none;
            }
        }
    }

    if (d.f[1] > 0) {
        if (g.w.get(e, .attack)) |at| {
            at.windup = 0;
            at.cd = @max(at.cd, 0.1);
        }
        d.f[1] -= c.dt;
        d.f[2] += c.dt;
        if (d.f[2] >= r_tick_interval) {
            d.f[2] -= r_tick_interval;
            cyclonePulse(g, e, h, false);
        }
        if (d.f[1] <= 0) {
            d.f[1] = 0;
            d.f[2] = 0;
            d.u[1] = 0;
            d.ent = @splat(.none);
            if (g.w.get(e, .attack)) |at| at.cd = 0;
            if (d.recast.active()) h.cd[3] = 0;
        }
    }

    if (d.recast.tick(c.dt)) |cd| {
        h.cd[3] = @max(0.0, cd - r_recast_win);
        h.cd_max[3] = @max(1.0, cd);
    }
}

pub fn aiCombo(g: *c.Game, e: c.Entity, h: *c.comp.Hero, st: *c.data.Stats, p: c.Vec2, slot: u8, a: *const c.data.Ability, tp: c.Vec2, vel: c.Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    _ = vel;
    if (dynConst(h).f[1] > 0) return false;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        2 => if (dist > st.range * 0.6 and dist <= a.range) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        0 => if (dist <= st.range + passive_bonus_range + 80) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        1 => if (dist < 380 and my_hp.hp < my_hp.max * 0.75) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p.add(c.dirTo(tp, p).mul(250)) } });
            return true;
        } else if (dist < 450 and ehp.hp < ehp.max * 0.55) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p.add(c.dirTo(p, tp).mul(250)) } });
            return true;
        },
        3 => if (dist <= a.radius * 1.15) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

const std = @import("std");

test "wukong passive grants bonus range, current-hp damage, and stackable armor shred" {
    const g = try c.testDuel(.wukong);
    defer g.destroy();

    const me = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6680, .y = 7000 }); // 280 units away: within 175+125+radii
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(me, .hero).?;
    try std.testing.expectEqual(@as(f32, 125), extraRange(h));

    const armor0 = g.w.get(foe, .stats).?.armor;
    const hp0 = g.w.get(foe, .health).?.hp;

    g.command(me, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(me, .stop);
    c.runSim(g, 0.05);

    const armor1 = g.w.get(foe, .stats).?.armor;
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expect(armor1 < armor0 * 0.80); // lvl 18 passive shreds 25%

    // Subsequent hits stack passive shred further
    g.command(me, .{ .attack = foe });
    c.runSim(g, 1.4);
    g.command(me, .stop);
    c.runSim(g, 0.05);

    const armor2 = g.w.get(foe, .stats).?.armor;
    try std.testing.expect(armor2 < armor1);
}

test "wukong Q resets basic attack, empowers strike, and shreds armor" {
    const g = try c.testDuel(.wukong);
    defer g.destroy();

    const me = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    // Trigger an attack cooldown first
    const at = g.w.get(me, .attack).?;
    at.cd = 0.8;
    g.command(me, .{ .cast = .{ .slot = 0, .at = .{ .x = 6600, .y = 7000 } } });
    try std.testing.expect(at.cd <= 0);
    try std.testing.expect(empoweredAttack(g.w.get(me, .hero).?));

    const armor0 = g.w.get(foe, .stats).?.armor;
    const hp0 = g.w.get(foe, .health).?.hp;
    g.command(me, .{ .attack = foe });
    c.runSim(g, 0.4);
    g.command(me, .stop);
    c.runSim(g, 0.05);

    try std.testing.expect(!empoweredAttack(g.w.get(me, .hero).?));
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0 - 200);
    try std.testing.expect(g.w.get(foe, .stats).?.armor < armor0 * 0.60); // passive + Q shred
}

test "wukong W dashes, grants invisibility, and spawns clone that attacks and procs passive" {
    const g = try c.testDuel(.wukong);
    defer g.destroy();

    const me = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const start_p = c.posOf(g, me);
    g.teleport(foe, start_p.add(.{ .x = 180, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const armor0 = g.w.get(foe, .stats).?.armor;
    const hp0 = g.w.get(foe, .health).?.hp;

    g.command(me, .{ .cast = .{ .slot = 1, .at = start_p.add(.{ .x = 0, .y = -320 }) } });
    c.runSim(g, 0.15);

    try std.testing.expectEqual(c.comp.Stealth.invisible, g.w.get(me, .unit).?.stealth);
    try std.testing.expect(!g.seen(me, 1));
    try std.testing.expect(c.posOf(g, me).dist(start_p) > 100);
    try std.testing.expectEqual(@as(u8, 1), c.summon.countOwned(g, me, w_clone_tag));

    // Wait for clone to swing at enemy and expire after 2s
    c.runSim(g, 1.3);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expect(g.w.get(foe, .stats).?.armor < armor0);

    c.runSim(g, 1.0);
    try std.testing.expectEqual(@as(u8, 0), c.summon.countOwned(g, me, w_clone_tag));
}

test "wukong E dashes to enemy, hits max 4 targets, grants AS, and can hop to wards" {
    const g = try c.testDuel(.wukong);
    defer g.destroy();

    const me = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const target_p = c.Vec2.init(6900, 7000);
    g.teleport(foe, target_p);

    var minions: [4]c.Entity = undefined;
    for (0..4) |i| {
        const off = c.Vec2.init(@as(f32, @floatFromInt(i)) * 40 - 60, 40);
        const mp = target_p.add(off);
        minions[i] = g.w.spawnWith(.{
            .pos = c.comp.Position{ .p = mp, .prev = mp },
            .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35 },
            .health = c.comp.Health{ .hp = 1000, .max = 1000 },
            .stats = c.data.Stats{ .hp = 1000 },
        });
    }
    g.tick();
    c.runSim(g, 0.05);

    const as0 = g.w.get(me, .stats).?.as_pct;
    g.command(me, .{ .cast = .{ .slot = 2, .at = target_p } });
    c.runSim(g, 0.5);

    try std.testing.expect(c.posOf(g, me).dist(target_p) < 120);
    try std.testing.expect(g.w.get(me, .stats).?.as_pct > as0 + 0.5);

    var damaged: u8 = 0;
    if (g.w.get(foe, .health).?.hp < g.w.get(foe, .health).?.max) damaged += 1;
    for (minions) |m_e| {
        if (g.w.get(m_e, .health).?.hp < 1000) damaged += 1;
    }
    try std.testing.expectEqual(@as(u8, 4), damaged);

    // Test E dashing to a placed ward
    const ward_p = c.posOf(g, me).add(.{ .x = 0, .y = 450 });
    g.command(me, .{ .place_ward = ward_p });
    g.w.get(me, .hero).?.cd[2] = 0;
    g.command(me, .{ .cast = .{ .slot = 2, .at = ward_p } });
    c.runSim(g, 0.5);
    try std.testing.expect(c.posOf(g, me).dist(ward_p) < 120);
}

test "wukong R spins, knocks up, speeds up per hit, allows movement, and locks other spells" {
    const g = try c.testDuel(.wukong);
    defer g.destroy();

    const me = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const ms0 = g.w.get(me, .stats).?.ms;
    const hp0 = g.w.get(foe, .health).?.hp;
    const h = g.w.get(me, .hero).?;

    g.command(me, .{ .cast = .{ .slot = 3, .at = .{ .x = 6520, .y = 7000 } } });
    c.runSim(g, 0.05);

    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expect(g.w.get(me, .stats).?.ms > ms0);
    try std.testing.expect(!canCast(g, me, h, 0, null));

    // Move while spinning
    const p_before = c.posOf(g, me);
    g.command(me, .{ .move = p_before.add(.{ .x = 0, .y = 300 }) });
    c.runSim(g, 0.5);
    try std.testing.expect(c.posOf(g, me).y > p_before.y + 50);

    // First 2.0s spin ends and opens the 8s recast window
    c.runSim(g, 1.6);
    try std.testing.expect(canCast(g, me, h, 0, null));
    try std.testing.expect(c.dynConst(h).recast.active());

    // Wait for initial knockup to wear off, then recast R for second 2.0s spin
    c.runSim(g, 0.5);
    g.command(me, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.05);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    try std.testing.expect(!canCast(g, me, h, 0, null));
    try std.testing.expect(!c.dynConst(h).recast.active());
    try std.testing.expect(h.cd[3] > 20.0);

    // Second spin ends after 2.0s
    c.runSim(g, 2.1);
    try std.testing.expect(canCast(g, me, h, 0, null));
}
