//! Ashe (艾希): Frost Shot slows & crit-scaling bonus, Q Ranger's Focus flurry, W Volley fan, E Hawkshot scout, R Enchanted Crystal Arrow.
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const dt = c.dt;
const effect = c.effect;
const projectile = c.projectile;
const spellbook = c.spellbook;
const kits = c.kits;
const kit_api = c.kit_api;

const hawk_tag: u8 = 42;
const hawk_arrived_tag: u8 = 43;
const hawk_speed: f32 = 2000;
const hawk_reveal_radius: f32 = 1000;
const hawk_linger_dur: f32 = 5.0;

const r_min_speed: f32 = 1500;
const r_max_speed: f32 = 2100;
const r_half_width: f32 = 130;
const r_splash_radius: f32 = 400;

pub const def: data.HeroDef = .{
    .name = "艾希",
    .title = "寒冰射手",
    .role = "射手",
    .lore = "弗雷尔卓德的寒冰射手，以霜冻箭矢与全图视野掌控战场节奏。",
    .passive = .{
        "冰霜射击",
        "普攻与技能施加2秒霜冻减速（20%–31%）；普攻对霜冻目标造成受暴击率加成的额外物理伤害，暴击不造成额外暴击伤害但使减速翻倍并在1秒内衰减。",
    },
    .base = .{
        .hp = 610,
        .mp = 280,
        .hp_regen = 0.7,
        .mp_regen = 1.4,
        .ad = 59,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 325,
        .range = 600,
    },
    .per = .{
        .hp = 105.82,
        .mp = 36.37,
        .hp_regen = 0.114,
        .mp_regen = 0.136,
        .ad = 3.61,
        .armor = 4.78,
        .mr = 1.35,
        .as_pct = 0.033,
    },
    .projectile_speed = 2000,
    .visual_base = .plume,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .botrk, .bloodthirster, .bastionbreaker },
    .abilities = .{
        .{
            .name = "集中火力",
            .desc = "普攻叠满4层专注后可激活，6秒内获得攻速加成并每次普攻射出5支箭矢。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 0.5,
            .mana = 30,
            .range = 600,
            .buff_dur = 6.0,
        },
        .{
            .name = "万箭齐发",
            .desc = "向扇形区域发射7–11支箭矢，对命中敌人造成物理伤害并施加暴击霜冻减速。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 18,
            .cd_per = 3.5,
            .mana = 75,
            .dmg = 60,
            .dmg_per = 35,
            .dtype = .physical,
            .range = 1200,
            .radius = 20,
            .speed = 2000,
            .windup = 0.25,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 2.0,
        },
        .{
            .name = "猎鹰之眼",
            .desc = "向全图任意地点释放猎鹰，沿途揭示区域并在终点提供5秒视野（最多2层充能）。",
            .kind = .special,
            .style = .summon_cast,
            .cd = 0.5,
            .mana = 0,
            .range = 15000,
            .radius = 1000,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "魔法水晶箭",
            .desc = "向全图方向射出冰晶巨箭，命中首名敌方英雄时碎裂并造成1–3.5秒眩晕与范围减速伤害。",
            .kind = .special,
            .style = .ult_control,
            .cd = 100,
            .cd_per = 20,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 200,
            .ap = 1.2,
            .dtype = .magic,
            .range = 15000,
            .radius = 400,
            .speed = 1800,
            .windup = 0.25,
            .recover = 0.05,
            .cc = .stun,
            .cc_dur = 2.0,
        },
    },
};

fn normalFrostSlow(level: u8) f32 {
    return effect.levelLerp(level, 0.20, 0.3118);
}

fn critFrostSlow(level: u8) f32 {
    return effect.levelLerp(level, 0.40, 0.6235);
}

fn isFrosted(g: *const Game, ashe: Entity, target: Entity) bool {
    const b = g.w.get(target, .buffs) orelse return false;
    for (b.list) |x| {
        if (x.kind == .slow and x.src.eql(ashe) and x.time > 0) return true;
    }
    return false;
}

fn applyFrost(g: *Game, src: Entity, dst: Entity, h: *const comp.Hero, is_crit: bool, dur_tag: f32) void {
    const slow_amt = if (is_crit) critFrostSlow(h.level) else normalFrostSlow(h.level);
    if (!effect.applyCc(g, src, dst, .slow, 2.0, slow_amt)) return;
    if (is_crit or dur_tag > 0) {
        if (g.w.get(dst, .buffs)) |b| {
            for (&b.list) |*x| {
                if (x.kind == .slow and x.src.eql(src)) {
                    x.dur = if (dur_tag > 0) dur_tag else 1.0;
                    break;
                }
            }
        }
    }
}

fn volleyWidthDeg(rank: u8) f32 {
    return switch (rank) {
        1 => 27.75,
        2, 3 => 37.0,
        else => 46.25,
    };
}

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const d = data.hero(h.kind);
    const base_ad = d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn syncHawkCharges(h: *comp.Hero, st: data.Stats) void {
    if (h.rank[2] == 0) return;
    const rank_f: f32 = @floatFromInt(h.rank[2] -| 1);
    const recharge = (90.0 - 10.0 * rank_f) * 100.0 / (100.0 + st.haste);
    if (h.kit.dyn.u[5] == 0) {
        spellbook.initCharges(h, 2, 2, recharge, 2);
        h.kit.dyn.u[5] = h.rank[2];
    } else if (h.kit.dyn.u[5] != h.rank[2]) {
        h.spell.charges[2].recharge = @max(0.1, recharge);
        if (h.spell.charges[2].timer > recharge) h.spell.charges[2].timer = recharge;
        h.kit.dyn.u[5] = h.rank[2];
    }
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const a = &data.hero(h.kind).abilities[slot];
    if (slot == 1 and h.rank[1] > 0) {
        return 75.0 - 5.0 * @as(f32, @floatFromInt(h.rank[1] -| 1));
    }
    return a.mana;
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    if (slot == 0) return h.kit.dyn.f[0] <= 0 and h.kit.dyn.stacks.count >= 4;
    return true;
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.kit.dyn.f[0] > 0) {
        const q_rank: f32 = @floatFromInt(@max(@as(u8, 1), h.kit.dyn.u[0]));
        s.as_pct += 0.10 + 0.10 * q_rank;
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const st = g.w.get(e, .stats).?.*;
    syncHawkCharges(h, st);

    if (h.kit.dyn.f[0] > 0) {
        h.kit.dyn.f[0] = @max(0.0, h.kit.dyn.f[0] - dt);
    } else if (h.kit.dyn.stacks.timer > 0) {
        h.kit.dyn.stacks.timer -= dt;
        if (h.kit.dyn.stacks.timer <= 0) {
            if (h.kit.dyn.stacks.count > 0) {
                h.kit.dyn.stacks.count -= 1;
                h.kit.dyn.stacks.timer = if (h.kit.dyn.stacks.count > 0) 1.0 else 0;
            }
        }
    }

    if (h.kit.dyn.f[3] > 0) {
        h.kit.dyn.f[3] = @max(0.0, h.kit.dyn.f[3] - dt);
        if (h.kit.dyn.f[3] <= 0) {
            h.kit.dyn.f[2] = 0;
            h.kit.dyn.ent[1] = .none;
            h.kit.dyn.ent[2] = .none;
        }
    }

    if (h.kit.dyn.u[6] > 0) {
        h.kit.dyn.f[1] -= dt;
        while (h.kit.dyn.u[6] > 0 and h.kit.dyn.f[1] <= 0) {
            const target = h.kit.dyn.ent[3];
            if (g.aliveUnit(target) == null) {
                h.kit.dyn.u[6] = 0;
                break;
            }
            const u = g.w.get(e, .unit) orelse {
                h.kit.dyn.u[6] = 0;
                break;
            };
            const pos = c.posOf(g, e);
            const tp = c.posOf(g, target);
            const dir = c.dirTo(pos, tp);
            const curves = [_]f32{ -26.0, 26.0, -52.0, 52.0 };
            const idx = h.kit.dyn.u[7] & 3;
            const q_ability = &data.hero(h.kind).abilities[0];
            _ = projectile.spawnHoming(g, .{
                .src = e,
                .team = u.team,
                .start = pos.add(dir.mul(u.radius + 8.0)),
                .target = target,
                .speed = def.projectile_speed,
                .dmg = 0,
                .dtype = .physical,
                .flags = .{},
                .ability = q_ability,
                .color = q_ability.color,
                .size = 20,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .vfx_variant = 0,
                .curve = curves[idx],
            });
            h.kit.dyn.u[7] +%= 1;
            h.kit.dyn.u[6] -= 1;
            h.kit.dyn.f[1] += 0.018;
        }
    }

    // Decay critical Frost slow from double slow down to normal Frost over the first second.
    const norm_s = normalFrostSlow(h.level);
    const crit_s = critFrostSlow(h.level);
    var bq = g.w.query(&.{ .buffs, .unit });
    while (bq.next()) |r| {
        if (!r.get(.unit).alive) continue;
        for (&r.get(.buffs).list) |*x| {
            if (x.kind == .slow and x.src.eql(e) and x.dur > 0) {
                if (x.time > 1.0) {
                    const t = @min(1.0, x.time - 1.0);
                    x.value = @min(x.value, norm_s + (crit_s - norm_s) * t);
                } else {
                    x.value = norm_s;
                    x.dur = 0;
                }
            }
        }
    }

    tickHawks(g, e, h);
    tickCrystalArrow(g, e, h);
}

fn tickHawks(g: *Game, e: Entity, h: *const comp.Hero) void {
    const team = c.teamOf(g, e);
    const e_ability = &data.hero(h.kind).abilities[2];
    var q = g.w.query(&.{ .summon, .pos, .order, .unit });
    while (q.next()) |r| {
        const s = r.get(.summon);
        const u = r.get(.unit);
        if (!u.alive or !s.owner.eql(e) or (s.tag != hawk_tag and s.tag != hawk_arrived_tag)) continue;
        const pos = r.get(.pos);
        const dest = r.get(.order).point;
        const delta = dest.sub(pos.p);
        const dist = delta.len();
        if (dist > 5.0) {
            const step = @min(dist, hawk_speed * dt);
            pos.p = pos.p.add(delta.norm().mul(step));
            pos.face = delta.angle();
        }
        if (pos.p.dist(dest) <= 5.0 and s.leash > 0) {
            pos.p = dest;
            s.leash = 0;
            s.tag = hawk_arrived_tag;
            g.emit(.{ .area = .{ .p = dest, .dir = pos.face, .radius = hawk_reveal_radius, .a = e_ability, .src = e } });
        }
        var eq = g.w.query(&.{ .unit, .pos });
        while (eq.next()) |er| {
            const eu = er.get(.unit);
            if (!eu.alive or eu.team == team) continue;
            if (er.get(.pos).p.dist(pos.p) <= hawk_reveal_radius) {
                eu.reveal = @max(eu.reveal, 0.5);
            }
        }
    }
}

fn killCrystalArrowProj(g: *Game, e: Entity, r_ability: *const data.Ability) void {
    var pq = g.w.query(&.{ .proj });
    while (pq.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(e) and p.ability == r_ability) {
            g.w.kill(r.e);
        }
    }
}

fn syncCrystalArrowProj(g: *Game, e: Entity, r_ability: *const data.Ability, p_pos: Vec2, dir_ang: f32) void {
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |r| {
        const p = r.get(.proj);
        if (p.src.eql(e) and p.ability == r_ability) {
            const ps = r.get(.pos);
            ps.p = p_pos;
            ps.face = dir_ang;
            return;
        }
    }
}

fn tickCrystalArrow(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.kit.dyn.u[3] == 0) return;
    const u = g.w.get(e, .unit) orelse {
        h.kit.dyn.u[3] = 0;
        return;
    };
    const r_ability = &data.hero(h.kind).abilities[3];

    const speed = @min(r_max_speed, r_min_speed + h.kit.dyn.f[4] * 300.0);
    const step = speed * dt;
    const from = h.kit.dyn.pt[1];
    const dir = h.kit.dyn.pt[2];
    const next = from.add(dir.mul(step));
    h.kit.dyn.f[4] += dt;
    h.kit.dyn.f[5] += step;
    h.kit.dyn.pt[1] = next;

    syncCrystalArrowProj(g, e, r_ability, next, dir.angle());

    if (g.fields.checkProjectile(u.team, from, next, r_half_width)) |fhit| {
        if (fhit.kind == .block_proj or fhit.kind == .intercept_first_proj) {
            g.emit(.{ .proj_interact = .{ .p = from, .src = e, .dst = fhit.field_owner, .kind = if (fhit.kind == .block_proj) .block else .intercept } });
            h.kit.dyn.u[3] = 0;
            killCrystalArrowProj(g, e, r_ability);
            return;
        }
    }

    var hit_hero: Entity = .none;
    var best_proj: f32 = std.math.floatMax(f32);
    var hq = g.w.query(&.{ .unit, .pos, .health });
    while (hq.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind != .hero or !g.targetable(r.e, u.team) or kits.realmIsolated(g, e, r.e)) continue;
        const tp = r.get(.pos).p;
        if (Vec2.segDist(tp, from, next) > r_half_width + tu.radius) continue;
        const d_along = tp.sub(from).dot(dir);
        if (d_along < best_proj) {
            best_proj = d_along;
            hit_hero = r.e;
        }
    }

    if (!hit_hero.isNone()) {
        h.kit.dyn.u[3] = 0;
        killCrystalArrowProj(g, e, r_ability);
        const hit_pos = c.posOf(g, hit_hero);
        const travel = h.kit.dyn.pt[0].dist(hit_pos);
        const stun_dur = std.math.clamp(1.0 + travel / 1120.0, 1.0, 3.5);
        const r_dmg = h.kit.dyn.f[6];

        h.kit.dyn.ent[0] = hit_hero;
        g.hit(.{ .src = e, .dst = hit_hero, .amount = r_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = r_ability.style });
        _ = effect.applyCc(g, e, hit_hero, .stun, stun_dur, 1.0);
        applyFrost(g, e, hit_hero, h, false, 0);
        if (g.w.get(hit_hero, .unit)) |hu| hu.reveal = @max(hu.reveal, 1.0);

        const splash = effect.queryCircle(g, e, u.team, hit_pos, r_splash_radius, .{ .exclude = hit_hero });
        for (splash.slice()) |sdst| {
            g.hit(.{ .src = e, .dst = sdst, .amount = r_dmg, .dtype = .magic, .flags = .{ .ability = true, .proc = true }, .style = r_ability.style });
            applyFrost(g, e, sdst, h, false, 0);
        }

        g.emit(.{ .area = .{ .p = hit_pos, .dir = dir.angle(), .radius = r_splash_radius, .a = r_ability, .src = e } });
        return;
    }

    if (next.x < -400 or next.x > 15200 or next.y < -400 or next.y > 15200 or h.kit.dyn.f[5] > 22000) {
        h.kit.dyn.u[3] = 0;
        killCrystalArrowProj(g, e, r_ability);
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) kit_api.BasicAttackMod {
    const st = g.w.get(e, .stats).?.*;
    const tu = g.w.get(target, .unit);
    const is_struct = if (tu) |u| u.kind.structure() else false;

    const is_crit = st.crit > 0 and g.prng.random().float(f32) < st.crit;
    h.kit.dyn.u[2] = if (is_crit) 1 else 0;

    const frost_mult: f32 = if (!is_struct and isFrosted(g, e, target))
        1.0 + 0.20 + st.crit * (0.75 + st.crit_dmg)
    else
        1.0;

    var bonus: f32 = (frost_mult - 1.0) * st.ad;
    if (h.kit.dyn.f[0] > 0) {
        const q_rank: f32 = @floatFromInt(@max(@as(u8, 1), h.kit.dyn.u[0]));
        const per_arrow = 0.205 + 0.015 * q_rank; // 22%..28% AD per arrow
        const eff_frost: f32 = if (is_struct) 1.0 else frost_mult;
        bonus = (5.0 * per_arrow * eff_frost - 1.0) * st.ad;
        return .{
            .bonus = bonus,
            .force_crit = st.crit > 0,
            .crit_mult = if (st.crit > 0) 1.0 else 0.0,
            .hit_style = .buff_haste,
            .vfx_slot = 0,
            .vfx_variant = 0,
        };
    }

    return .{
        .bonus = bonus,
        .force_crit = st.crit > 0,
        .crit_mult = if (st.crit > 0) 1.0 else 0.0,
        .hit_style = .buff_haste,
        .vfx_slot = 0,
        .vfx_variant = 1,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kit.dyn.f[0] > 0) {
        h.kit.dyn.u[6] = 4;
        h.kit.dyn.u[7] = 0;
        h.kit.dyn.f[1] = 0.018;
        h.kit.dyn.ent[3] = target;
        const pos = c.posOf(g, e);
        const dir = c.dirTo(pos, c.posOf(g, target));
        g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = 120, .a = &data.hero(h.kind).abilities[0], .src = e } });
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (tu.kind.structure()) return;

    if (flags.basic) {
        if (!flags.proc and h.kit.dyn.f[0] <= 0) {
            _ = h.kit.dyn.stacks.add(4, 4.0);
        }
        applyFrost(g, src, dst, h, h.kit.dyn.u[2] != 0, 0);
        return;
    }

    if (flags.ability and !flags.proc) {
        if (dst.eql(h.kit.dyn.ent[0])) {
            h.kit.dyn.ent[0] = .none;
            return;
        }
        // Volley arrow impact: deal damage once per enemy per cast and apply crit Frost to heroes.
        if (alreadyHitVolley(g, src, dst, h)) return;
        markVolleyHit(g, src, dst, h);
        const w_ability = &data.hero(h.kind).abilities[1];
        if (h.kit.dyn.f[2] > 0) {
            g.hit(.{ .src = src, .dst = dst, .amount = h.kit.dyn.f[2], .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = w_ability.style });
        }
        applyFrost(g, src, dst, h, tu.kind == .hero, 1.02);
    }
}

fn alreadyHitVolley(g: *const Game, src: Entity, dst: Entity, h: *const comp.Hero) bool {
    if (h.kit.dyn.f[3] > 0) {
        for (h.kit.dyn.ent[1..3]) |he| if (he.eql(dst)) return true;
    }
    if (g.w.get(dst, .buffs)) |b| {
        for (b.list) |x| {
            if (x.kind == .slow and x.src.eql(src) and x.dur > 1.01 and x.time > 1.35) return true;
        }
    }
    return false;
}

fn markVolleyHit(g: *Game, src: Entity, dst: Entity, h: *comp.Hero) void {
    _ = g;
    _ = src;
    const idx = 1 + (h.kit.dyn.u[1] % 2);
    h.kit.dyn.ent[idx] = dst;
    h.kit.dyn.u[1] +%= 1;
}

pub fn special(ctx: kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const rank = ctx.spell.rank;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit).?;
    const dir = c.dirTo(pos, ctx.cursor);

    switch (ctx.slot) {
        0 => {
            h.kit.dyn.stacks = .{};
            h.kit.dyn.f[0] = a.buff_dur;
            h.kit.dyn.u[0] = rank;
            if (g.w.get(e, .attack)) |at| at.cd = 0;
        },
        1 => {
            const count: usize = 6 + @as(usize, rank);
            const spread = std.math.degreesToRadians(volleyWidthDeg(rank));
            const base_ang = dir.angle();
            const start_off = u.radius + 44.0;
            const w_dmg = 60.0 + 35.0 * @as(f32, @floatFromInt(rank -| 1)) + bonusAd(h, ctx.stats);
            h.kit.dyn.f[2] = w_dmg;
            h.kit.dyn.f[3] = 0.70;
            h.kit.dyn.ent[1] = .none;
            h.kit.dyn.ent[2] = .none;
            const w_ability = &data.hero(h.kind).abilities[1];
            for (0..count) |i| {
                const frac = if (count > 1) @as(f32, @floatFromInt(i)) / @as(f32, @floatFromInt(count - 1)) - 0.5 else 0.0;
                const adir = Vec2.fromAngle(base_ang + frac * spread);
                _ = projectile.spawnLinear(g, .{
                    .src = e,
                    .team = u.team,
                    .start = pos.add(adir.mul(start_off)),
                    .dir = adir,
                    .speed = a.speed,
                    .range = a.range,
                    .width = a.radius,
                    .dmg = 0,
                    .dtype = .physical,
                    .flags = .{ .ability = true },
                    .pierce = false,
                    .ability = w_ability,
                    .color = a.color,
                    .size = 24,
                });
            }
        },
        2 => {
            const dest = Vec2.init(
                std.math.clamp(ctx.cursor.x, 100.0, 14700.0),
                std.math.clamp(ctx.cursor.y, 100.0, 14700.0),
            );
            const fly_t = pos.dist(dest) / hawk_speed;
            _ = g.w.spawnWith(.{
                .pos = comp.Position{ .p = pos, .prev = pos, .face = dir.angle(), .prev_face = dir.angle() },
                .unit = comp.Unit{ .kind = .summon, .team = u.team, .radius = 1 },
                .health = comp.Health{ .hp = 1, .max = 1 },
                .mover = comp.Mover{ .dash_t = 1e6 },
                .order = comp.Order{ .point = dest },
                .buffs = comp.Buffs{},
                .summon = c.summon.Comp{
                    .owner = e,
                    .kind = .soldier,
                    .ttl = fly_t + hawk_linger_dur,
                    .untargetable = true,
                    .tag = hawk_tag,
                },
            });
        },
        3 => {
            const start = pos.add(dir.mul(u.radius));
            h.kit.dyn.u[3] = 1;
            h.kit.dyn.u[4] = rank;
            h.kit.dyn.pt[0] = pos;
            h.kit.dyn.pt[1] = start;
            h.kit.dyn.pt[2] = dir;
            h.kit.dyn.f[4] = 0;
            h.kit.dyn.f[5] = 0;
            h.kit.dyn.f[6] = ctx.dmg;
            const r_ability = &data.hero(h.kind).abilities[3];
            killCrystalArrowProj(g, e, r_ability);
            _ = projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = 0,
                .range = 22000,
                .width = r_half_width,
                .dmg = 0,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .pierce = true,
                .blockable = false,
                .reflectable = false,
                .no_collide = true,
                .ability = r_ability,
                .color = a.color,
                .size = 64,
            });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = a;
    switch (slot) {
        0 => if (canCast(g, e, h, 0, p) and dist <= st.range + 150) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = p } });
            return true;
        },
        1 => if (dist <= 1150) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        2 => return false,
        3 => if (dist <= 2800 and (ehp.hp < ehp.max * 0.85 or dist > 500)) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "ashe kit" {
    if (@hasField(data.HeroKind, "ashe")) {
        const g = try c.testDuel(@field(data.HeroKind, "ashe"));
        defer g.destroy();

        const enemy = g.heroes[1][0];
        while (g.w.get(enemy, .hero).?.level < 18) g.giveXp(enemy, 1000);
        g.teleport(enemy, .{ .x = 6900, .y = 7000 });
        g.tick();

        const hp_before = g.w.get(enemy, .health).?.hp;
        const ashe_h = g.w.get(g.player, .hero).?;

        // W applies Frost slow & damages enemy.
        g.command(g.player, .{ .cast = .{ .slot = 1, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.7);
        try std.testing.expect(g.w.get(enemy, .health).?.hp < hp_before);
        try std.testing.expect(g.w.get(enemy, .buffs).?.has(.slow));

        // 4 basic attacks build 4 Focus stacks, then Q activates flurry.
        var attacks: usize = 0;
        while (ashe_h.kit.dyn.stacks.count < 4 and attacks < 360) : (attacks += 1) {
            g.command(g.player, .{ .attack = enemy });
            g.tick();
        }
        try std.testing.expect(ashe_h.kit.dyn.stacks.count == 4);
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, g.player) } });
        g.tick();
        try std.testing.expect(ashe_h.kit.dyn.f[0] > 0);
        const q_mod = modifyBasicAttack(g, g.player, ashe_h, enemy);
        try std.testing.expectEqual(@as(u8, 0), q_mod.vfx_slot);
        try std.testing.expectEqual(@as(?data.Style, .buff_haste), q_mod.hit_style);
        g.command(g.player, .{ .attack = enemy });
        var q_flurry_projs: usize = 0;
        var qt: usize = 0;
        while (qt < 60) : (qt += 1) {
            g.tick();
            var pq = g.w.query(&.{ .proj });
            var cur: usize = 0;
            while (pq.next()) |pr| {
                const p = pr.get(.proj);
                if (p.src.eql(g.player) and p.ability == &data.hero(.ashe).abilities[0]) cur += 1;
            }
            q_flurry_projs = @max(q_flurry_projs, cur);
            if (q_flurry_projs >= 4) break;
        }
        try std.testing.expect(q_flurry_projs >= 4);

        // E Hawkshot reveals distant fog and emits arrival flare.
        g.command(g.player, .{ .stop = {} });
        g.events.clearRetainingCapacity();
        const far_pt = Vec2.init(11000, 11000);
        g.command(g.player, .{ .cast = .{ .slot = 2, .at = far_pt } });
        c.runSim(g, 3.8);
        try std.testing.expect(g.inSight(0, far_pt));
        const e_name = def.abilities[2].name;
        var saw_e_area = false;
        for (g.events.items) |ev| {
            if (ev == .area and std.mem.eql(u8, ev.area.a.name, e_name)) saw_e_area = true;
        }
        try std.testing.expect(saw_e_area);

        // R Enchanted Crystal Arrow spawns visual projectile, stuns enemy hero from distance, and emits area impact.
        g.events.clearRetainingCapacity();
        g.teleport(enemy, .{ .x = 8400, .y = 7000 });
        g.tick();
        g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, enemy) } });
        c.runSim(g, 1.8);
        try std.testing.expect(g.w.get(enemy, .buffs).?.has(.stun));
        const r_name = def.abilities[3].name;
        var saw_r_area = false;
        for (g.events.items) |ev| {
            if (ev == .area and std.mem.eql(u8, ev.area.a.name, r_name)) saw_r_area = true;
        }
        try std.testing.expect(saw_r_area);
    }
}
