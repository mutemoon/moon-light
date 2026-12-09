//! Kindred (千珏) — Eternal Hunters: Marksman / Jungler. Spec: docs/wiki/kindred.md.
const std = @import("std");
const c = @import("common.zig");

const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;
const Hero = c.comp.Hero;
const Stats = c.data.Stats;
const Ability = c.data.Ability;
const dt = c.dt;

// DynState layout:
// - perm_u: Mark of the Kindred permanent stacks
// - ent[0]: Lamb's marked enemy hero
// - ent[1]: Wolf's marked wild monster
// - ent[2]: E (Mounting Dread) marked target
// - ent[3]: E 3rd-hit Wolf pounce target (in flight)
// - f[0]: W (Wolf's Frenzy) remaining duration
// - f[1]: Lamb mark re-selection cooldown
// - f[2]: Wolf mark re-selection cooldown
// - f[3]: W bite tick cooldown
// - f[4]: E mark remaining duration
// - f[5]: R (Lamb's Respite) remaining duration
// - f[6]: Q AS buff remaining duration (drives bow VFX aura)
// - f[7]: E cast arrow flight timer
// - f[8]: E Wolf pounce flight timer
// - f[9]: E Wolf pounce pending damage
// - f[10]: Q mid-vault arrow release timer
// - pt[0]: W zone center
// - pt[1]: R zone center
// - u[0]: W rank at cast
// - u[1]: E hit stack count (0..2; 3rd hit triggers Wolf pounce)
// - u[2]: E rank at cast
// - u[3]: R rank at cast
// - u[4]: Wolf detached state (0 = hovering with Lamb, 1 = prowling in W territory)
// - u[5]: Q rank pending mid-vault arrow release (0 = none)
// - u[6]: R late-stage inner spiral emitted flag (0 = not yet, 1 = emitted)

const mark_remark_cd: f32 = 15.0;
const q_dash_range: f32 = 300.0;
const q_dash_speed: f32 = 1100.0;
const q_arrow_speed: f32 = 1800.0;
const q_arrow_range: f32 = 500.0;
const q_as_dur: f32 = 4.0;
const q_as_base: f32 = 0.35;
const q_as_per_mark: f32 = 0.05;

const w_radius: f32 = 500.0;
const w_dur: f32 = 8.5;
const w_bite_interval: f32 = 0.75;

const e_base_range: f32 = 500.0;
const e_dur: f32 = 4.0;
const e_slow: f32 = 0.30;
const e_slow_dur: f32 = 1.0;
const e_arrow_speed: f32 = 2300.0;
const e_pounce_speed: f32 = 2100.0;

const r_radius: f32 = 535.0;
const r_dur: f32 = 4.0;
const r_min_hp_frac: f32 = 0.10;

const w_wolf_tag: u8 = 1;
const e_wolf_tag: u8 = 2;
const q_arrow_delay: f32 = 0.12;
const marker_e_base: f32 = 10.0;
const marker_r_floor: f32 = 42.0;

pub const def: c.data.HeroDef = .{
    .name = "千珏",
    .title = "永猎双子",
    .role = "远程 · 射手打野",
    .lore = "羊灵挽弓，狼灵噬魂；凡被双子印记锁定之人，终将在林间迎来终末。",
    .passive = .{ "千珏之印", "标记敌方英雄或大型野怪，击杀或助攻叠层，提升攻击距离与技能伤害" },
    .base = .{
        .hp = 610,
        .mp = 300,
        .hp_regen = 1.4,
        .mp_regen = 1.4,
        .ad = 65,
        .armor = 29,
        .mr = 30,
        .attack_speed = 0.644,
        .ms = 325,
        .range = 500,
    },
    .per = .{
        .hp = 104,
        .mp = 35,
        .hp_regen = 0.11,
        .mp_regen = 0.08,
        .ad = 3.25,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.0385,
    },
    .projectile_speed = 2000,
    .visual_base = .ash,
    .abilities = .{
        .{
            .name = "舞动之箭",
            .desc = "向目标方向翻滚至多 300 码，射出至多 3 支箭矢伤害敌人并获得随印记层数成长的攻速加成",
            .kind = .special,
            .style = .dash_strike,
            .cd = 9,
            .mana = 35,
            .dmg = 40,
            .dmg_per = 25,
            .dtype = .physical,
            .range = 300,
            .radius = 500,
            .windup = 0,
            .recover = 0.06,
        },
        .{
            .name = "狼灵狂热",
            .desc = "狼灵标记 500 码领域，持续 8.5 秒自动撕咬区域内敌人造成魔法伤害",
            .kind = .special,
            .style = .zone_magic,
            .cd = 18,
            .cd_per = 1,
            .mana = 40,
            .dmg = 25,
            .dmg_per = 5,
            .ap = 0.20,
            .dtype = .magic,
            .range = 500,
            .radius = 500,
            .windup = 0.10,
            .recover = 0.06,
        },
        .{
            .name = "横生惧意",
            .desc = "射箭减速目标 30% 并标记；第 3 次普攻触发狼灵扑击造成物理伤害与已损生命额外伤害",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 14,
            .cd_per = 1.5,
            .mana = 50,
            .dmg = 80,
            .dmg_per = 30,
            .dtype = .physical,
            .range = 500,
            .radius = 500,
            .windup = 0.14,
            .recover = 0.08,
        },
        .{
            .name = "羊灵生息",
            .desc = "在脚下展开持续 4 秒的庇护领域，领域内单位生命不会低于 10% 最大生命，结束时为范围内单位治疗",
            .kind = .special,
            .style = .ult_control,
            .cd = 160,
            .cd_per = 20,
            .mana = 100,
            .range = 535,
            .radius = 535,
            .windup = 0.15,
            .recover = 0.08,
        },
    },
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .boots, .berserkers, .trinity_force, .infinity_edge, .botrk, .bloodthirster, .deaths_dance },
};

fn bonusAd(h: *const Hero, st: Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn isLargeWild(kind: c.data.UnitKind) bool {
    return switch (kind) {
        .blue_buff, .red_buff, .wolf_big, .turtle, .hen_big, .bug_big, .dragon, .baron => true,
        else => false,
    };
}

fn inRespite(h: *const Hero, p: Vec2) bool {
    return h.kit.dyn.f[5] > 0 and p.dist(h.kit.dyn.pt[1]) <= r_radius;
}

fn setMarkerBuff(g: *Game, src: Entity, dst: Entity, min_v: f32, max_v: f32, val: f32, dur: f32) void {
    const bf = g.w.get(dst, .buffs) orelse return;
    for (&bf.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value >= min_v and x.value <= max_v) {
            x.value = val;
            x.time = dur;
            x.dur = dur;
            return;
        }
    }
    bf.add(.{ .kind = .stats, .value = val, .time = dur, .dur = dur, .src = src });
}

fn clearMarkerBuff(g: *Game, src: Entity, dst: Entity, min_v: f32, max_v: f32) void {
    if (dst.isNone()) return;
    const bf = g.w.get(dst, .buffs) orelse return;
    var changed = false;
    for (&bf.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value >= min_v and x.value <= max_v) {
            x.* = .{};
            changed = true;
        }
    }
    if (changed) bf.settle();
}

fn findETarget(g: *Game, src: Entity, h: *const Hero, cursor: ?Vec2) Entity {
    const pos = c.posOf(g, src);
    const max_r = e_base_range + extraRange(h);
    const team = c.teamOf(g, src);
    if (cursor) |cur| {
        var best: Entity = .none;
        var bd: f32 = std.math.floatMax(f32);
        var q = g.w.query(&.{ .unit, .pos, .health });
        while (q.next()) |r| {
            const u = r.get(.unit);
            if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
            const ep = r.get(.pos).p;
            if (ep.dist(pos) - u.radius > max_r) continue;
            const d = ep.dist(cur) - if (u.kind == .hero) @as(f32, 120.0) else 0.0;
            if (d < bd) {
                bd = d;
                best = r.e;
            }
        }
        return best;
    }
    return c.nearestEnemy(g, src, pos, max_r);
}

pub fn extraRange(h: *const Hero) f32 {
    const stacks = h.kit.dyn.perm_u;
    if (stacks < 4) return 0;
    const steps = (stacks - 4) / 3;
    return @min(250.0, 75.0 + @as(f32, @floatFromInt(steps)) * 25.0);
}

pub fn blocksDamage(g: *const Game, dst: Entity, h: *const Hero, _: Entity) bool {
    if (h.kit.dyn.f[5] <= 0) return false;
    const pos = g.w.get(dst, .pos) orelse return false;
    if (pos.p.dist(h.kit.dyn.pt[1]) > r_radius) return false;
    const hp = g.w.get(dst, .health) orelse return false;
    return hp.hp <= hp.max * r_min_hp_frac + 0.05;
}

pub fn onHurt(g: *Game, e: Entity, h: *Hero, max_hp: f32, _: f32, _: c.data.DamageType) void {
    const pos = g.w.get(e, .pos) orelse return;
    if (!inRespite(h, pos.p)) return;
    const hp = g.w.get(e, .health) orelse return;
    const floor = max_hp * r_min_hp_frac;
    if (hp.hp <= floor + 1.0) {
        if (hp.hp < floor) hp.hp = floor;
        setMarkerBuff(g, e, e, 41.5, 42.5, marker_r_floor, 0.25);
    }
}

pub fn onDamageDealt(g: *Game, _: Entity, dst: Entity, h: *Hero, _: *const c.comp.Unit, _: f32, _: c.comp.DamageFlags) void {
    if (h.kit.dyn.f[5] <= 0) return;
    const dpos = g.w.get(dst, .pos) orelse return;
    if (dpos.p.dist(h.kit.dyn.pt[1]) > r_radius) return;
    const dhp = g.w.get(dst, .health) orelse return;
    const floor = dhp.max * r_min_hp_frac;
    if (dhp.hp <= floor + 1.0) {
        if (dhp.hp < floor) dhp.hp = floor;
    }
}

pub fn onHeroTakedown(g: *Game, killer: Entity, victim: Entity) void {
    const kh = g.w.get(killer, .hero) orelse return;
    if (victim.eql(kh.kit.dyn.ent[0])) {
        kh.kit.dyn.perm_u +|= 1;
        kh.kit.dyn.ent[0] = .none;
        kh.kit.dyn.f[1] = mark_remark_cd;
    }
}

pub fn onKill(_: *Game, _: Entity, kh: *Hero, victim: Entity, victim_kind: c.data.UnitKind) void {
    if (victim_kind.wild() and victim.eql(kh.kit.dyn.ent[1])) {
        kh.kit.dyn.perm_u +|= 1;
        kh.kit.dyn.ent[1] = .none;
        kh.kit.dyn.f[2] = mark_remark_cd;
    }
}

pub fn modifyBasicAttack(_: *Game, _: Entity, _: *const Hero, _: Entity) c.kit_api.BasicAttackMod {
    return .{ .vfx_slot = 0, .vfx_variant = 1 };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = &h.kit.dyn;
    if (d.f[4] <= 0 or d.f[7] > 0 or !target.eql(d.ent[2])) return;
    d.u[1] +|= 1;
    const pos = c.posOf(g, e);
    const tp = c.posOf(g, target);
    if (d.u[1] < 3) {
        setMarkerBuff(g, e, target, 0.5, 11.0, @floatFromInt(d.u[1]), d.f[4]);
        g.emit(.{ .area = .{ .p = tp, .dir = tp.sub(pos).angle(), .radius = 85, .a = &def.abilities[2], .src = e, .variant = 2 } });
        return;
    }

    const st = g.w.get(e, .stats).?.*;
    const thp = g.w.get(target, .health) orelse return;
    const missing_hp = @max(0.0, thp.max - thp.hp);
    const rank = d.u[2];
    const base = 80.0 + 30.0 * @as(f32, @floatFromInt(rank -| 1)) + bonusAd(h, st);
    const pct = 0.08 + 0.005 * @as(f32, @floatFromInt(@min(d.perm_u, 40)));
    var total = base + missing_hp * pct;
    if (thp.hp <= thp.max * (0.25 + 0.50 * st.crit)) total *= 1.5;

    clearMarkerBuff(g, e, target, 0.5, 11.0);
    d.ent[2] = .none;
    d.u[1] = 0;
    d.f[4] = 0;

    // Wolf lunges from Kindred onto the target to deliver the Mounting Dread execute maul.
    const team = c.teamOf(g, e);
    const pounce_dur = @max(0.06, pos.dist(tp) / e_pounce_speed);
    _ = c.projectile.spawnHoming(g, .{
        .src = e,
        .team = team,
        .start = pos,
        .target = target,
        .speed = e_pounce_speed,
        .dmg = 0,
        .dtype = .physical,
        .flags = .{ .ability = true },
        .ability = &def.abilities[2],
        .color = def.abilities[2].color,
        .no_collide = true,
        .blockable = false,
        .reflectable = false,
        .vfx_slot = 2,
        .vfx_variant = 1,
    });
    c.summon.killOldest(g, e, e_wolf_tag, 0);
    const wolf_e = c.summon.spawn(g, .{
        .owner = e,
        .team = team,
        .kind = .pet,
        .p = pos,
        .hp = 9999,
        .ad = 0,
        .ms = 900,
        .range = 80,
        .attack_speed = 0.5,
        .radius = 40,
        .ttl = pounce_dur + 0.08,
        .leash = 2400,
        .untargetable = true,
        .tag = e_wolf_tag,
    });
    _ = c.effect.dashUnit(g, wolf_e, .{ .cursor = tp, .range = pos.dist(tp) + 10.0, .speed = e_pounce_speed, .wall_mode = .free });
    d.ent[3] = target;
    d.f[8] = pounce_dur;
    d.f[9] = total;
}

fn fireQArrows(g: *Game, e: Entity, h: *const Hero, rank: u8) void {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const st = g.w.get(e, .stats).?.*;
    const bad = bonusAd(h, st);
    const q_dmg = 40.0 + 25.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.75 * bad;
    const search_r = q_arrow_range + extraRange(h);
    var picked: [3]Entity = @splat(.none);
    var picked_d: [3]f32 = @splat(std.math.floatMax(f32));
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const dist = r.get(.pos).p.dist(pos) - u.radius;
        if (dist > search_r) continue;
        // Prioritize heroes slightly over minions while picking up to 3 targets.
        const score = dist - if (u.kind == .hero) @as(f32, 120.0) else 0.0;
        var slot_i: usize = 3;
        for (0..3) |i| {
            if (score < picked_d[i]) {
                slot_i = i;
                break;
            }
        }
        if (slot_i < 3) {
            var j: usize = 2;
            while (j > slot_i) : (j -= 1) {
                picked[j] = picked[j - 1];
                picked_d[j] = picked_d[j - 1];
            }
            picked[slot_i] = r.e;
            picked_d[slot_i] = score;
        }
    }
    var fired_dir: f32 = if (g.w.get(e, .pos)) |ps| ps.face else 0;
    for (picked) |tgt| {
        if (tgt.isNone()) continue;
        const tp = c.posOf(g, tgt);
        fired_dir = tp.sub(pos).angle();
        _ = c.projectile.spawnHoming(g, .{
            .src = e,
            .team = team,
            .start = pos,
            .target = tgt,
            .speed = q_arrow_speed,
            .dmg = q_dmg,
            .dtype = .physical,
            .flags = .{ .ability = true },
            .ability = &def.abilities[0],
            .color = def.abilities[0].color,
            .vfx_slot = 0,
            .vfx_variant = 0,
            .hit_style = .dash_strike,
        });
    }
    g.emit(.{ .area = .{ .p = pos, .dir = fired_dir, .radius = 120, .a = &def.abilities[0], .src = e, .variant = 0 } });
}

pub fn canCast(g: *Game, e: Entity, h: *const Hero, slot: u8, cursor: ?Vec2) bool {
    if (slot == 2) return !findETarget(g, e, h, cursor).isNone();
    return true;
}

pub fn aim(g: *Game, e: Entity, p: Vec2) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kit.dyn.f[1] > 0) return;
    const team = c.teamOf(g, e);
    if (team >= 2) return;
    var best: Entity = .none;
    var bd: f32 = 450.0;
    for (g.heroes[1 - team]) |fe| {
        if (g.aliveUnit(fe) == null or g.hollow(fe)) continue;
        const d = c.posOf(g, fe).dist(p);
        if (d < bd) {
            bd = d;
            best = fe;
        }
    }
    if (!best.isNone()) h.kit.dyn.ent[0] = best;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = &ctx.h.kit.dyn;
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);

    switch (ctx.slot) {
        0 => { // Q: Dance of Arrows
            _ = c.effect.dashUnit(ctx.g, ctx.e, .{
                .cursor = ctx.cursor,
                .range = q_dash_range,
                .speed = q_dash_speed,
                .wall_mode = .cross_if_landable,
                .arc_h = 1.05,
            });
            d.f[10] = q_arrow_delay;
            d.u[5] = ctx.spell.rank;
            const as_bonus = q_as_base + q_as_per_mark * @as(f32, @floatFromInt(d.perm_u));
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                b.add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = q_as_dur });
            }
            d.f[6] = q_as_dur;
        },
        1 => { // W: Wolf's Frenzy
            const delta = ctx.cursor.sub(pos);
            const center = ctx.g.nav.snap(pos.add(delta.norm().mul(@min(delta.len(), w_radius))));
            d.pt[0] = center;
            d.f[0] = w_dur;
            d.f[3] = 0.28; // Wolf swoops to zone and bites promptly
            d.u[0] = ctx.spell.rank;
            d.u[4] = 1;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 1);
            if (ctx.g.fields.spawnGroundZone(ctx.e, team, center, w_radius, w_dur, 0, 0, .magic)) |fi| {
                ctx.g.fields.list[fi].slot = 1;
            }
            c.summon.killOldest(ctx.g, ctx.e, w_wolf_tag, 0);
            const wolf_e = c.summon.spawn(ctx.g, .{
                .owner = ctx.e,
                .team = team,
                .kind = .pet,
                .p = pos,
                .hp = 9999,
                .ad = 0,
                .ms = 680,
                .range = 130,
                .attack_speed = 0.5,
                .radius = 40,
                .ttl = w_dur,
                .leash = 2400,
                .untargetable = true,
                .tag = w_wolf_tag,
            });
            _ = c.effect.dashUnit(ctx.g, wolf_e, .{ .cursor = center, .range = pos.dist(center) + 10.0, .speed = 1450.0, .wall_mode = .free });
        },
        2 => { // E: Mounting Dread
            const tgt = findETarget(ctx.g, ctx.e, ctx.h, ctx.cursor);
            if (tgt.isNone()) return;
            clearMarkerBuff(ctx.g, ctx.e, d.ent[2], 0.5, 11.0);
            d.ent[2] = tgt;
            d.u[1] = 0;
            d.u[2] = ctx.spell.rank;
            d.f[4] = e_dur;
            const tp = c.posOf(ctx.g, tgt);
            d.f[7] = @max(0.04, pos.dist(tp) / e_arrow_speed);
            _ = c.projectile.spawnHoming(ctx.g, .{
                .src = ctx.e,
                .team = team,
                .start = pos,
                .target = tgt,
                .speed = e_arrow_speed,
                .dmg = 0,
                .dtype = .physical,
                .flags = .{ .ability = true },
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .no_collide = true,
                .blockable = false,
                .reflectable = false,
                .vfx_slot = 2,
                .vfx_variant = 0,
            });
        },
        3 => { // R: Lamb's Respite
            d.pt[1] = pos;
            d.f[5] = r_dur;
            d.u[3] = ctx.spell.rank;
            d.u[6] = 0;
            ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
            if (ctx.g.fields.spawnGroundZone(ctx.e, team, pos, r_radius, r_dur, 0, 0, .magic)) |fi| {
                ctx.g.fields.list[fi].slot = 3;
                ctx.g.fields.list[fi].charge_dur = r_dur;
            }
        },
        else => {},
    }
}

pub fn tick(g: *Game, e: Entity, h: *Hero) void {
    const d = &h.kit.dyn;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    // Passive mark cooldowns & auto-selection
    if (d.f[1] > 0) d.f[1] = @max(0.0, d.f[1] - dt);
    if (d.f[2] > 0) d.f[2] = @max(0.0, d.f[2] - dt);

    if (!d.ent[0].isNone() and g.aliveUnit(d.ent[0]) == null) d.ent[0] = .none;
    if (d.ent[0].isNone() and d.f[1] <= 0 and team < 2) {
        var best: Entity = .none;
        var bd: f32 = std.math.floatMax(f32);
        for (g.heroes[1 - team]) |fe| {
            if (g.aliveUnit(fe) == null or g.hollow(fe)) continue;
            const dist = c.posOf(g, fe).dist(pos);
            if (dist < bd) {
                bd = dist;
                best = fe;
            }
        }
        d.ent[0] = best;
    }

    if (!d.ent[1].isNone() and g.aliveUnit(d.ent[1]) == null) d.ent[1] = .none;
    if (d.ent[1].isNone() and d.f[2] <= 0) {
        var best_wild: Entity = .none;
        var bd: f32 = std.math.floatMax(f32);
        var wq = g.w.query(&.{ .wild, .unit, .pos });
        while (wq.next()) |r| {
            const u = r.get(.unit);
            if (!u.alive or !isLargeWild(u.kind)) continue;
            const dist = r.get(.pos).p.dist(pos);
            if (dist < bd) {
                bd = dist;
                best_wild = r.e;
            }
        }
        d.ent[1] = best_wild;
    }

    // Q AS buff VFX timer & mid-vault arrow release
    if (d.f[6] > 0) d.f[6] = @max(0.0, d.f[6] - dt);
    if (d.f[10] > 0) {
        d.f[10] -= dt;
        if (d.f[10] <= 0) {
            d.f[10] = 0;
            const rank = d.u[5];
            d.u[5] = 0;
            if (rank > 0) fireQArrows(g, e, h, rank);
        }
    }

    // E cast arrow impact
    if (d.f[7] > 0) {
        d.f[7] -= dt;
        if (d.f[7] <= 0) {
            d.f[7] = 0;
            if (!d.ent[2].isNone() and g.aliveUnit(d.ent[2]) != null) {
                _ = c.effect.applyCc(g, e, d.ent[2], .slow, e_slow_dur, e_slow);
                setMarkerBuff(g, e, d.ent[2], 0.5, 11.0, marker_e_base, d.f[4]);
                const tp = c.posOf(g, d.ent[2]);
                g.emit(.{ .area = .{ .p = tp, .dir = tp.sub(pos).angle(), .radius = 95, .a = &def.abilities[2], .src = e, .variant = 0 } });
            }
        }
    }

    // E 3rd-hit Wolf pounce impact
    if (d.f[8] > 0) {
        d.f[8] -= dt;
        if (d.f[8] <= 0) {
            d.f[8] = 0;
            c.summon.killOldest(g, e, e_wolf_tag, 0);
            if (!d.ent[3].isNone() and g.aliveUnit(d.ent[3]) != null) {
                const tp = c.posOf(g, d.ent[3]);
                g.hit(.{ .src = e, .dst = d.ent[3], .amount = d.f[9], .dtype = .physical, .flags = .{ .ability = true }, .style = .bolt_phys });
                g.emit(.{ .area = .{ .p = tp, .dir = tp.sub(pos).angle(), .radius = 125, .a = &def.abilities[2], .src = e, .variant = 1 } });
            }
            d.ent[3] = .none;
            d.f[9] = 0;
        }
    }

    // E mark decay
    if (d.f[4] > 0) {
        d.f[4] -= dt;
        if (d.f[4] <= 0 or g.aliveUnit(d.ent[2]) == null) {
            clearMarkerBuff(g, e, d.ent[2], 0.5, 11.0);
            d.f[4] = 0;
            d.f[7] = 0;
            d.u[1] = 0;
            d.ent[2] = .none;
        }
    }

    // W Wolf's Frenzy zone bites & prowling Wolf movement
    if (d.f[0] > 0) {
        d.f[0] -= dt;
        d.f[3] -= dt;
        const tgt = c.nearestEnemy(g, e, d.pt[0], w_radius);
        const wolf_e_opt = c.summon.findOwned(g, e, w_wolf_tag);
        if (wolf_e_opt) |we| {
            if (g.w.get(we, .order)) |wo| {
                if (!tgt.isNone()) {
                    const tp = c.posOf(g, tgt);
                    if (c.posOf(g, we).dist(tp) > 95.0) {
                        wo.* = .{ .kind = .move, .point = tp };
                    } else {
                        wo.* = .{};
                    }
                } else {
                    const ang = g.time * 1.8;
                    wo.* = .{ .kind = .move, .point = d.pt[0].add(Vec2.fromAngle(ang).mul(w_radius * 0.45)) };
                }
            }
        }
        if (d.f[3] <= 0 and d.f[0] > 0) {
            d.f[3] = w_bite_interval;
            if (!tgt.isNone()) {
                const st = g.w.get(e, .stats).?.*;
                const thp = g.w.get(tgt, .health).?;
                const tp = c.posOf(g, tgt);
                if (wolf_e_opt) |we| {
                    if (c.posOf(g, we).dist(tp) > 75.0) {
                        _ = c.effect.dashUnit(g, we, .{ .cursor = tp, .range = w_radius, .speed = 1350.0, .wall_mode = .free });
                    }
                }
                const base = 25.0 + 5.0 * @as(f32, @floatFromInt(d.u[0] -| 1));
                const dmg = base + 0.20 * bonusAd(h, st) + 0.20 * st.ap + (0.015 + 0.005 * @as(f32, @floatFromInt(@min(d.perm_u, 20)))) * thp.hp;
                g.hit(.{ .src = e, .dst = tgt, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                const bite_dir = if (wolf_e_opt) |we| tp.sub(c.posOf(g, we)).angle() else tp.sub(d.pt[0]).angle();
                g.emit(.{ .area = .{ .p = tp, .dir = bite_dir, .radius = 95, .a = &def.abilities[1], .src = e, .variant = 0 } });
            }
        }
        if (d.f[0] <= 0) {
            d.f[0] = 0;
            d.u[4] = 0;
            g.fields.clearSlot(g, e, 1);
            c.summon.killOldest(g, e, w_wolf_tag, 0);
            g.emit(.{ .area = .{ .p = d.pt[0], .dir = 0, .radius = w_radius, .a = &def.abilities[1], .src = e, .variant = 1 } });
        }
    }

    // R Lamb's Respite floor protection & end heal
    if (d.f[5] > 0) {
        d.f[5] -= dt;
        var uq = g.w.query(&.{ .unit, .pos, .health });
        while (uq.next()) |r| {
            const u = r.get(.unit);
            if (!u.alive or u.kind.structure()) continue;
            if (r.get(.pos).p.dist(d.pt[1]) > r_radius) continue;
            const hp = r.get(.health);
            const floor = hp.max * r_min_hp_frac;
            if (hp.hp < floor) hp.hp = floor;
            if (hp.hp <= floor + 1.0) {
                setMarkerBuff(g, e, r.e, 41.5, 42.5, marker_r_floor, 0.20);
            }
        }
        if (d.f[5] <= 1.2 and d.f[5] > 0 and d.u[6] == 0) {
            d.u[6] = 1;
            g.emit(.{ .area = .{ .p = d.pt[1], .dir = 0, .radius = r_radius * 0.55, .a = &def.abilities[3], .src = e, .variant = 2 } });
        }
        if (d.f[5] <= 0) {
            d.f[5] = 0;
            d.u[6] = 0;
            g.fields.clearSlot(g, e, 3);
            const heal_amt = 225.0 + 75.0 * @as(f32, @floatFromInt(d.u[3] -| 1));
            var hq = g.w.query(&.{ .unit, .pos, .health });
            while (hq.next()) |r| {
                const u = r.get(.unit);
                if (!u.alive or u.kind.structure()) continue;
                const rp = r.get(.pos).p;
                if (rp.dist(d.pt[1]) <= r_radius) {
                    clearMarkerBuff(g, e, r.e, 41.5, 42.5);
                    _ = c.effect.healUnit(g, e, r.e, heal_amt);
                    g.emit(.{ .area = .{ .p = rp, .dir = 0, .radius = 85, .a = &def.abilities[3], .src = e, .variant = 1 } });
                }
            }
            g.emit(.{ .area = .{ .p = d.pt[1], .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e, .variant = 0 } });
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const p = ctx.p;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (ctx.slot) {
        3 => if (my_hp.hp < my_hp.max * 0.28 and dist <= r_radius) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        },
        1 => if (dist <= w_radius + 150) {
            const d = tp.sub(p);
            const at = p.add(d.norm().mul(@min(d.len(), w_radius * 0.85)));
            g.command(e, .{ .cast = .{ .slot = 1, .at = at } });
            return true;
        },
        2 => if (dist <= e_base_range + extraRange(ctx.h) * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        0 => if (dist <= ctx.st.range + extraRange(ctx.h) + 250) {
            const lead = tp.add(ctx.vel.mul(0.15));
            const at = if (dist > ctx.st.range) lead else p.add(Vec2.init(-(lead.y - p.y), lead.x - p.x).norm().mul(q_dash_range));
            g.command(e, .{ .cast = .{ .slot = 0, .at = at } });
            return true;
        },
        else => {},
    }
    return false;
}

test "Kindred Passive: Mark of the Kindred grants stacks on marked kill and increases attack range" {
    const g = try c.testDuel(.kindred);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    try std.testing.expectEqual(@as(f32, 0), extraRange(h));
    try std.testing.expect(h.kit.dyn.ent[0].eql(foe));

    const fhp = g.w.get(foe, .health).?.hp;
    g.hit(.{ .src = p, .dst = foe, .amount = fhp + 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.05);

    try std.testing.expectEqual(@as(u16, 1), h.kit.dyn.perm_u);

    const monster = g.spawnMonster(.blue_buff, .{ .x = 6650, .y = 7000 }, 0, 0);
    g.tick();
    h.kit.dyn.f[2] = 0;
    h.kit.dyn.ent[1] = .none;
    c.runSim(g, 0.05);
    try std.testing.expect(h.kit.dyn.ent[1].eql(monster));

    const mhp = g.w.get(monster, .health).?.hp;
    g.hit(.{ .src = p, .dst = monster, .amount = mhp + 500, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.05);
    try std.testing.expectEqual(@as(u16, 2), h.kit.dyn.perm_u);

    h.kit.dyn.perm_u = 4;
    try std.testing.expectEqual(@as(f32, 75), extraRange(h));
    h.kit.dyn.perm_u = 25;
    try std.testing.expectEqual(@as(f32, 250), extraRange(h));
}

test "Kindred Q: Dance of Arrows dashes, fires arrows, and grants AS buff" {
    const g = try c.testDuel(.kindred);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6780, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const base_as = g.w.get(p, .stats).?.as_pct;
    const hp0 = g.w.get(foe, .health).?.hp;
    const p0 = g.w.get(p, .pos).?.p;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.5);

    try std.testing.expect(g.w.get(p, .pos).?.p.x > p0.x + 150);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
    try std.testing.expect(g.w.get(p, .stats).?.as_pct >= base_as + 0.34);
}

test "Kindred W: Wolf's Frenzy creates zone and Wolf attacks enemies inside" {
    const g = try c.testDuel(.kindred);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    g.command(p, .stop);
    const hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 1.0);

    try std.testing.expect(h.kit.dyn.f[0] > 7.0);
    try std.testing.expect(c.summon.findOwned(g, p, w_wolf_tag) != null);
    var saw_w_field = false;
    for (g.fields.list) |fld| {
        if (fld.kind == .ground_zone and fld.owner.eql(p) and fld.slot == 1 and fld.left > 0) {
            saw_w_field = true;
            break;
        }
    }
    try std.testing.expect(saw_w_field);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp0);
}

test "Kindred E: Mounting Dread slows and 3rd attack triggers Wolf pounce damage" {
    const g = try c.testDuel(.kindred);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max * 0.75;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.35);

    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(h.kit.dyn.ent[2].eql(foe));

    const hp_before_aa = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 3.0);
    g.command(p, .stop);

    try std.testing.expect(h.kit.dyn.f[4] == 0);
    try std.testing.expect(h.kit.dyn.f[8] == 0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_aa - 250.0);
}

test "Kindred R: Lamb's Respite prevents dropping below 10% HP and heals on expiry" {
    const g = try c.testDuel(.kindred);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.25);
    try std.testing.expect(h.kit.dyn.f[5] > 3.0);
    var saw_r_field = false;
    for (g.fields.list) |fld| {
        if (fld.kind == .ground_zone and fld.owner.eql(p) and fld.slot == 3 and fld.left > 0) {
            saw_r_field = true;
            break;
        }
    }
    try std.testing.expect(saw_r_field);

    const php = g.w.get(p, .health).?;
    g.hit(.{ .src = foe, .dst = p, .amount = php.max * 2.0, .dtype = .true_damage, .flags = .{ .ability = true } });
    c.runSim(g, 0.1);

    try std.testing.expect(g.w.get(p, .unit).?.alive);
    try std.testing.expect(php.hp >= php.max * 0.10 - 1.0);
    const hp_at_floor = php.hp;

    c.runSim(g, 4.0);
    try std.testing.expect(h.kit.dyn.f[5] == 0);
    try std.testing.expect(php.hp > hp_at_floor + 300.0);
}
