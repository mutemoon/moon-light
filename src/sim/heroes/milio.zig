//! Milio (The Gentle Flame) — clean-room hero kit implementation.
const std = @import("std");
const c = @import("common.zig");
const style = @import("../../style.zig");

const q_speed: f32 = 1350;
const q_range: f32 = 1000;
const q_width: f32 = 75;
const q_knockback: f32 = 300;
const q_knockup_dur: f32 = 0.35;
const q_bounce_dist: f32 = 240;
const q_bounce_dur: f32 = 0.78;
const q_bounce_arc_h: f32 = 2.8;
const q_explode_r: f32 = 270;
const q_slow_amt: f32 = 0.40;
const q_slow_dur: f32 = 1.5;

const w_range: f32 = 650;
const w_zone_r: f32 = 350;
const w_dur: f32 = 6.0;
const w_pulse_interval: f32 = 1.0;
const w_follow_speed: f32 = 420;
const w_bonus_range: f32 = 100;

const e_range: f32 = 650;
const e_dur: f32 = 2.5;
const e_recast_lock: f32 = 0.50;

const r_range: f32 = 700;
const r_dur: f32 = 3.0;
const r_windup: f32 = 0.45;

const passive_ap_ratio: f32 = 0.15;
const passive_dur: f32 = 5.0;
const passive_max_stacks: u8 = 3;

const cc_kinds = [_]c.comp.BuffKind{
    .slow,
    .root,
    .grounded,
    .silence,
    .disarm,
    .blind,
    .stun,
    .knockup,
    .fear,
    .charm,
    .taunt,
    .suppress,
    .polymorph,
};

pub const def: c.data.HeroDef = .{
    .name = "米利奥",
    .title = "温煦之焰",
    .role = "辅助",
    .lore = "以温和之焰守护同伴、击退强敌的远程软辅。",
    .passive = .{ "火焰同行", "普攻与技能命中敌人或增益友军会赋予火焰之力，使普攻与技能附带额外 15% AP 魔法伤害。" },
    .base = .{
        .hp = 560,
        .mp = 380,
        .hp_regen = 5.0,
        .mp_regen = 11.5,
        .ad = 48,
        .armor = 26,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 88,
        .mp = 45,
        .hp_regen = 0.55,
        .mp_regen = 0.45,
        .ad = 3.0,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1500,
    .abilities = .{
        .{
            .name = "超级巨焰",
            .desc = "踢出大火球击退首个命中的敌人 300 码并打断其施法，随后火球弹跳向前方落地爆炸，造成范围魔法伤害与 40% 减速。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12,
            .cd_per = 1,
            .mana = 80,
            .dmg = 70,
            .dmg_per = 45,
            .ap = 0.50,
            .dtype = .magic,
            .range = q_range,
            .radius = q_width,
            .speed = q_speed,
            .pierce = false,
            .explode = q_explode_r,
            .push = q_knockback,
            .cc = .knockup,
            .cc_dur = q_knockup_dur,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "温暖篝火",
            .desc = "召唤随行篝火领域，持续治疗范围内友军并提升 100 攻击距离与火焰强化；再次施放可引导篝火跟随指定友军。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 28,
            .cd_per = 2,
            .mana = 90,
            .range = w_range,
            .radius = w_zone_r,
            .buff_dur = w_dur,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "加油！",
            .desc = "最多储存 2 层充能。为一名友军（或自己）提供护盾、移速加成与火焰强化，持续 2.5 秒。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 17,
            .cd_per = 1,
            .mana = 50,
            .range = e_range,
            .shield = 60,
            .shield_per = 30,
            .ap = 0.30,
            .buff_dur = e_dur,
            .windup = 0.12,
            .recover = 0.08,
        },
        .{
            .name = "生生不息",
            .desc = "蓄力后释放温暖烈焰净化 700 范围内所有友军的控制效果，并为其提供治疗、护盾与火焰强化。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 140,
            .cd_per = 20,
            .mana = 100,
            .range = r_range,
            .radius = r_range,
            .shield = 200,
            .shield_per = 100,
            .ap = 0.80,
            .buff_dur = r_dur,
            .windup = r_windup,
            .recover = 0.15,
        },
    },
    .skill_order = .{ 2, 1, 0 },
    .build = &.{ .dorans_ring, .ionian_boots, .rylais, .liandrys, .zhonyas, .rabadons },
};

fn findAllyHero(g: *c.Game, src: c.Entity, cursor: c.Vec2, range: f32) c.Entity {
    const my_team = c.teamOf(g, src);
    const my_pos = c.posOf(g, src);
    var best: c.Entity = src;
    var best_d: f32 = my_pos.dist(cursor);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or u.kind != .hero) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const p = r.get(.pos).p;
        if (p.dist(my_pos) > range + u.radius) continue;
        const d = p.dist(cursor);
        if (d < best_d) {
            best_d = d;
            best = r.e;
        }
    }
    return best;
}

fn findLowestAllyHero(g: *c.Game, src: c.Entity, range: f32) c.Entity {
    const my_team = c.teamOf(g, src);
    const my_pos = c.posOf(g, src);
    var best: c.Entity = src;
    var best_frac: f32 = 2.0;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or u.kind != .hero) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        if (r.get(.pos).p.dist(my_pos) > range + u.radius) continue;
        const hp = r.get(.health);
        const frac = hp.hp / @max(1.0, hp.max);
        if (frac < best_frac) {
            best_frac = frac;
            best = r.e;
        }
    }
    return best;
}

fn cleanseUnit(b: *c.comp.Buffs) void {
    for (cc_kinds) |k| b.remove(k);
}

fn grantTrackedShield(g: *c.Game, src: c.Entity, dst: c.Entity, amount: f32, dur: f32) void {
    c.effect.shieldUnit(g, dst, amount, dur);
    if (g.w.get(dst, .buffs)) |b| {
        for (&b.list) |*x| {
            if (x.kind == .shield and x.src.isNone()) {
                x.src = src;
            }
        }
    }
}

fn grantEmpower(g: *c.Game, src: c.Entity, dst: c.Entity, stacks: u8, dur: f32) void {
    if (g.w.get(dst, .buffs)) |b| {
        b.add(.{
            .kind = .empower,
            .value = @floatFromInt(stacks),
            .time = dur,
            .src = src,
        });
    }
}

fn findSlotField(g: *c.Game, owner: c.Entity, kind: c.field.Kind, slot: u8) ?*c.field.Field {
    for (&g.fields.list) |*f| {
        if (f.kind == kind and f.left > 0 and f.owner.eql(owner) and f.slot == slot) return f;
    }
    return null;
}

fn pulseCampfire(g: *c.Game, e: c.Entity, h: *c.comp.Hero, center: c.Vec2, variant: u8) void {
    const my_team = c.teamOf(g, e);
    const r_idx = c.rankIdx(@max(h.rank[1], 1), 5);
    const ap: f32 = if (g.w.get(e, .stats)) |st| st.ap else 0;
    const heal_amt = 14.0 + 4.0 * @as(f32, @floatFromInt(r_idx)) + 0.08 * ap;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (!u.alive or u.team != my_team or u.kind != .hero) continue;
        if (c.kits.realmIsolated(g, e, r.e)) continue;
        if (r.get(.pos).p.dist(center) > w_zone_r + u.radius) continue;
        _ = c.effect.healUnit(g, e, r.e, heal_amt);
        grantEmpower(g, e, r.e, 1, 1.5);
        if (g.w.get(r.e, .buffs)) |b| {
            for (&b.list) |*x| {
                if (x.kind == .stats and x.src.eql(e) and x.stats.range > 0) x.* = .{};
            }
            b.settle();
            b.add(.{
                .kind = .stats,
                .time = 1.2,
                .stats = .{ .range = w_bonus_range },
                .src = e,
            });
        }
    }
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = w_zone_r, .a = &def.abilities[1], .src = e, .variant = variant } });
}

pub fn onAbilityCast(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot == 2 and h.spell.charges[2].max >= 2) {
        h.cd[2] = if (h.spell.charges[2].charges > 0) @min(h.cd[2], e_recast_lock) else h.spell.charges[2].timer;
    } else if (slot == 3) {
        g.fx(c.posOf(g, e), .{
            .kind = .telegraph_ring,
            .dur = r_windup,
            .radius = r_range,
            .team = c.teamOf(g, e),
            .color = style.gold,
        });
    }
}

pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2) bool {
    if (slot != 1) return false;
    const zone_f = findSlotField(g, e, .ground_zone, 1) orelse return false;
    const new_ally = findAllyHero(g, e, cursor, w_range * 1.5);
    zone_f.target = new_ally;
    h.kit.dyn.ent[0] = new_ally;
    if (findSlotField(g, e, .tether, 1)) |tf| {
        tf.target = new_ally;
    }
    const target_p = if (!new_ally.isNone()) c.posOf(g, new_ally) else zone_f.p;
    g.emit(.{ .area = .{ .p = target_p, .dir = 0, .radius = w_zone_r, .a = &def.abilities[1], .src = e, .variant = 1 } });
    return true;
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.rank[2] > 0) {
        const haste = if (g.w.get(e, .stats)) |st| st.haste else 0;
        const base_cd = 17.0 - @as(f32, @floatFromInt(h.rank[2] - 1));
        const recharge = @max(0.1, base_cd * 100.0 / (100.0 + haste));
        if (h.spell.charges[2].max != 2) {
            c.spellbook.initCharges(h, 2, 2, recharge, 2);
        } else {
            h.spell.charges[2].recharge = recharge;
        }
    }

    // Clear Q1 flight flag if Q1 expired without hitting an enemy.
    if (h.kit.dyn.u[2] != 0) {
        if (h.kit.dyn.ent[1].isNone() or g.w.get(h.kit.dyn.ent[1], .proj) == null) {
            h.kit.dyn.u[2] = 0;
            h.kit.dyn.ent[1] = .none;
        }
    }

    // Q2 bounce detonation countdown.
    if (h.kit.dyn.f[0] > 0) {
        h.kit.dyn.f[0] -= c.dt;
        if (h.kit.dyn.f[0] <= 0) {
            h.kit.dyn.f[0] = 0;
            const land_p = h.kit.dyn.pt[0];
            const q_ab = &def.abilities[0];
            _ = c.circleHit(g, e, land_p, q_explode_r, q_ab, h.kit.dyn.f[1], .slow, q_slow_dur, q_slow_amt, .{});
            g.emit(.{ .area = .{ .p = land_p, .dir = h.kit.dyn.f[2], .radius = q_explode_r, .a = q_ab, .src = e, .variant = 0 } });
        }
    }

    // W Cozy Campfire glide & pulse ticks.
    if (findSlotField(g, e, .ground_zone, 1)) |zf| {
        if (!zf.target.isNone() and g.aliveUnit(zf.target) != null) {
            const tp = c.posOf(g, zf.target);
            const delta = tp.sub(zf.p);
            const dist = delta.len();
            const step = w_follow_speed * c.dt;
            if (dist > 1.0) {
                zf.p = if (dist <= step) tp else zf.p.add(delta.mul(step / dist));
            }
            if (findSlotField(g, e, .tether, 1)) |tf| {
                tf.p = zf.p;
                tf.target = zf.target;
            }
        } else if (findSlotField(g, e, .tether, 1)) |tf| {
            tf.* = .{};
        }
        h.kit.dyn.f[3] -= c.dt;
        if (h.kit.dyn.f[3] <= 0) {
            h.kit.dyn.f[3] += w_pulse_interval;
            pulseCampfire(g, e, h, zf.p, 0);
        }
    } else {
        if (findSlotField(g, e, .tether, 1)) |tf| tf.* = .{};
        h.kit.dyn.ent[0] = .none;
        h.kit.dyn.f[3] = 0;
    }

    if (h.kit.dyn.u[0] > 0) {
        if (g.w.get(e, .buffs)) |b| {
            if (!b.has(.empower)) h.kit.dyn.u[0] = 0;
        }
    }
}

pub fn empoweredAttack(g: *const c.Game, e: c.Entity, h: *const c.comp.Hero) bool {
    _ = g;
    _ = e;
    return h.kit.dyn.u[0] > 0;
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, target: c.Entity) c.kit_api.BasicAttackMod {
    _ = target;
    if (h.kit.dyn.u[0] == 0) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    return .{
        .magic_bonus = st.ap * passive_ap_ratio,
        .hit_style = .bolt_magic,
    };
}

pub fn onDamageDealt(
    g: *c.Game,
    src: c.Entity,
    dst: c.Entity,
    h: *c.comp.Hero,
    tu: *const c.comp.Unit,
    dealt: f32,
    flags: c.comp.DamageFlags,
) void {
    if (flags.proc or dealt <= 0) return;
    if (!flags.basic and !flags.ability) return;

    // Q1 primary hit: knockback, interrupt, and trigger parabolic bounce + landing telegraph_ring.
    if (flags.ability and h.kit.dyn.u[2] == 1 and !tu.kind.structure()) {
        h.kit.dyn.u[2] = 0;
        h.kit.dyn.ent[1] = .none;
        const dst_pos = c.posOf(g, dst);
        c.effect.displaceUnit(g, dst, c.posOf(g, src), q_knockback);
        _ = c.effect.applyCc(g, src, dst, .knockup, q_knockup_dur, 0);
        if (g.w.get(dst, .hero)) |dh| {
            dh.cast = .{};
            dh.kit.dyn.channel.active = false;
        }
        const kick_dir = c.Vec2.fromAngle(h.kit.dyn.f[2]);
        const land_pos = dst_pos.add(kick_dir.mul(q_bounce_dist));
        const q_ab = &def.abilities[0];
        const my_team = c.teamOf(g, src);
        g.emit(.{ .area = .{ .p = dst_pos, .dir = h.kit.dyn.f[2], .radius = 95, .a = q_ab, .src = src, .variant = 2 } });
        g.fx(land_pos, .{
            .kind = .telegraph_ring,
            .dur = q_bounce_dur,
            .radius = q_explode_r,
            .team = my_team,
            .color = style.vfx_pal.ember,
        });
        _ = c.projectile.spawnLinear(g, .{
            .src = src,
            .team = my_team,
            .start = dst_pos,
            .dir = kick_dir,
            .speed = q_bounce_dist / q_bounce_dur,
            .range = q_bounce_dist,
            .width = 40,
            .dmg = 0,
            .dtype = .magic,
            .no_collide = true,
            .blockable = false,
            .reflectable = false,
            .arc_h = q_bounce_arc_h,
            .ability = q_ab,
            .color = q_ab.color,
            .vfx_slot = 0,
            .vfx_variant = 1,
        });
        h.kit.dyn.f[0] = q_bounce_dur;
        h.kit.dyn.pt[0] = land_pos;
    }

    // Passive Firesmith bonus damage on abilities when already charged.
    if (flags.ability and h.kit.dyn.u[0] > 0) {
        if (g.w.get(src, .stats)) |st| {
            const bonus = st.ap * passive_ap_ratio;
            if (bonus > 0) {
                g.hit(.{
                    .src = src,
                    .dst = dst,
                    .amount = bonus,
                    .dtype = .magic,
                    .flags = .{ .ability = true, .proc = true },
                    .style = .ult_burst,
                });
            }
        }
    }

    // Stack / refresh Firesmith flame power.
    h.kit.dyn.u[0] = @min(passive_max_stacks, h.kit.dyn.u[0] + 1);
    grantEmpower(g, src, src, h.kit.dyn.u[0], passive_dur);
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const r_idx = c.rankIdx(ctx.spell.rank, 5);
    switch (ctx.spell.origin_slot) {
        0 => {
            const p = c.posOf(g, e);
            const u = g.w.get(e, .unit);
            const rad: f32 = if (u) |unit| unit.radius else 0;
            const dir = c.dirTo(p, ctx.cursor);
            const q1 = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = if (u) |unit| unit.team else 255,
                .start = p.add(dir.mul(rad)),
                .dir = dir,
                .speed = q_speed,
                .range = q_range,
                .width = q_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .pierce = false,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .vfx_slot = 0,
                .vfx_variant = 0,
            });
            h.kit.dyn.ent[1] = q1;
            h.kit.dyn.u[2] = 1;
            h.kit.dyn.f[1] = ctx.dmg;
            h.kit.dyn.f[2] = dir.angle();
        },
        1 => {
            g.fields.clearSlot(g, e, 1);
            const p = c.posOf(g, e);
            const to = ctx.cursor.sub(p);
            const dist = to.len();
            const dir = if (dist > 1.0) to.mul(1.0 / dist) else c.Vec2.init(1, 0);
            const zone_p = p.add(dir.mul(@min(dist, w_range)));
            const my_team = c.teamOf(g, e);
            const ally = findAllyHero(g, e, zone_p, w_range + w_zone_r);
            h.kit.dyn.ent[0] = ally;
            h.kit.dyn.f[3] = w_pulse_interval;
            if (g.fields.spawnGroundZone(e, my_team, zone_p, w_zone_r, w_dur, 0, 0, .magic)) |zi| {
                g.fields.list[zi].slot = 1;
                g.fields.list[zi].target = ally;
            }
            if (!ally.isNone()) {
                if (g.fields.spawnTether(e, ally, my_team, zone_p, 0, w_dur, 0, .magic)) |ti| {
                    g.fields.list[ti].slot = 1;
                    g.fields.list[ti].resolve_pull = false;
                }
            }
            pulseCampfire(g, e, h, zone_p, 2);
        },
        2 => {
            const ally = findAllyHero(g, e, ctx.cursor, e_range);
            const shield_amt = 60.0 + 30.0 * @as(f32, @floatFromInt(r_idx)) + 0.30 * ctx.stats.ap;
            const ms_bonus = 0.12 + 0.02 * @as(f32, @floatFromInt(r_idx));
            grantTrackedShield(g, e, ally, shield_amt, e_dur);
            if (g.w.get(ally, .buffs)) |b| {
                b.add(.{
                    .kind = .ms,
                    .value = ms_bonus,
                    .time = e_dur,
                    .src = e,
                });
            }
            grantEmpower(g, e, ally, 1, passive_dur);
            const ap = c.posOf(g, ally);
            g.emit(.{ .area = .{ .p = ap, .dir = c.dirTo(c.posOf(g, e), ap).angle(), .radius = 120, .a = ctx.spell.def, .src = e } });
        },
        3 => {
            const r_ult = c.rankIdx(ctx.spell.rank, 3);
            const heal_amt = 150.0 + 100.0 * @as(f32, @floatFromInt(r_ult)) + 0.50 * ctx.stats.ap;
            const shield_amt = 200.0 + 100.0 * @as(f32, @floatFromInt(r_ult)) + 0.80 * ctx.stats.ap;
            const my_team = c.teamOf(g, e);
            const my_pos = c.posOf(g, e);
            g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = r_range, .a = ctx.spell.def, .src = e, .variant = 0 } });
            var q = g.w.query(&.{ .unit, .pos, .health });
            while (q.next()) |r| {
                const u = r.get(.unit);
                if (!u.alive or u.team != my_team or u.kind.structure()) continue;
                if (c.kits.realmIsolated(g, e, r.e)) continue;
                const ally_p = r.get(.pos).p;
                if (ally_p.dist(my_pos) > r_range + u.radius) continue;
                _ = c.effect.healUnit(g, e, r.e, heal_amt);
                grantTrackedShield(g, e, r.e, shield_amt, r_dur);
                if (g.w.get(r.e, .buffs)) |b| cleanseUnit(b);
                grantEmpower(g, e, r.e, 1, passive_dur);
                g.emit(.{ .area = .{ .p = ally_p, .dir = 0, .radius = 150, .a = ctx.spell.def, .src = e, .variant = 1 } });
            }
        },
        else => {},
    }
}

pub fn aiCombo(
    g: *c.Game,
    e: c.Entity,
    h: *c.comp.Hero,
    st: *c.data.Stats,
    p: c.Vec2,
    slot: u8,
    a: *const c.data.Ability,
    tp: c.Vec2,
    vel: c.Vec2,
    dist: f32,
    ehp: *const c.comp.Health,
) bool {
    _ = h;
    _ = st;
    _ = a;
    _ = ehp;
    switch (slot) {
        0 => if (dist <= q_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.22)) } });
            return true;
        },
        1 => {
            if (findSlotField(g, e, .ground_zone, 1) != null) return false;
            const ally = findLowestAllyHero(g, e, w_range);
            const ahp = g.w.get(ally, .health) orelse return false;
            if (dist <= 750 or ahp.hp < ahp.max * 0.85) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = c.posOf(g, ally) } });
                return true;
            }
        },
        2 => {
            const ally = findLowestAllyHero(g, e, e_range);
            const ahp = g.w.get(ally, .health) orelse return false;
            if (ahp.hp < ahp.max * 0.85 or dist <= 800) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = c.posOf(g, ally) } });
                return true;
            }
        },
        3 => {
            const ally = findLowestAllyHero(g, e, r_range);
            const ahp = g.w.get(ally, .health) orelse return false;
            const my_hp = g.w.get(e, .health) orelse return false;
            if (dist <= r_range and (ahp.hp < ahp.max * 0.65 or my_hp.hp < my_hp.max * 0.65)) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "milio Q damages, knocks back, interrupts, telegraphs bounce, and slows in AoE" {
    const g = try c.testDuel(.milio);
    defer g.destroy();

    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    g.w.get(foe, .hero).?.mp = g.w.get(foe, .stats).?.mp;
    const foe_hp_before = g.w.get(foe, .health).?.hp;
    const foe_x_before = c.posOf(g, foe).x;

    // Simulate enemy winding up an ability cast to verify Q1 interrupts.
    g.w.get(foe, .hero).?.cast = .{ .slot = 0, .t = 1.0, .at = .{ .x = 6400, .y = 7000 } };

    g.command(g.player, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.70);

    const foe_hp_mid = g.w.get(foe, .health).?.hp;
    const foe_x_after = c.posOf(g, foe).x;
    try std.testing.expect(foe_hp_mid < foe_hp_before);
    try std.testing.expect(foe_x_after > foe_x_before + 150);
    try std.testing.expectEqual(@as(u8, 255), g.w.get(foe, .hero).?.cast.slot);

    // Bounce landing telegraph_ring should be active before Q2 detonates.
    var saw_q_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == q_explode_r) {
        saw_q_ring = true;
    };
    try std.testing.expect(saw_q_ring);

    // Wait for Q2 bounce detonation -> deals AoE damage & slows target.
    c.runSim(g, 0.90);
    g.command(g.player, .stop);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_mid);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
}

test "milio W spawns campfire zone with heal/range/recast and E grants 2-charge shield + MS" {
    const g = try c.testDuel(.milio);
    defer g.destroy();

    g.giveGold(g.player, 5000, null);
    g.command(g.player, .{ .buy = .rabadons });
    c.runSim(g, 0.05);

    const h = g.w.get(g.player, .hero).?;
    const ally = g.heroes[0][1];
    g.teleport(ally, .{ .x = 6650, .y = 7000 });
    g.tick();
    h.mp = g.w.get(g.player, .stats).?.mp;
    const base_range = g.w.get(g.player, .stats).?.range;
    const base_ms = g.w.get(g.player, .stats).?.ms;

    // Damage self and cast W on self.
    const hp = g.w.get(g.player, .health).?;
    hp.hp = hp.max * 0.5;
    const hp_before = hp.hp;
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = c.posOf(g, g.player) } });
    c.runSim(g, 0.40);
    try std.testing.expect(findSlotField(g, g.player, .ground_zone, 1) != null);
    try std.testing.expect(g.w.get(g.player, .health).?.hp > hp_before);
    try std.testing.expect(g.w.get(g.player, .stats).?.range >= base_range + w_bonus_range - 1.0);

    // Recast W toward ally -> retargets Cozy Campfire follow target.
    g.command(g.player, .{ .cast = .{ .slot = 1, .at = c.posOf(g, ally) } });
    c.runSim(g, 0.10);
    try std.testing.expect(findSlotField(g, g.player, .ground_zone, 1).?.target.eql(ally));

    // Verify E 2-charge bank, shield, and movespeed boost.
    try std.testing.expectEqual(@as(u8, 2), h.spell.charges[2].max);
    try std.testing.expectEqual(@as(u8, 2), h.spell.charges[2].charges);
    g.command(g.player, .{ .cast = .{ .slot = 2, .at = c.posOf(g, g.player) } });
    c.runSim(g, 0.30);
    try std.testing.expectEqual(@as(u8, 1), h.spell.charges[2].charges);
    try std.testing.expect(g.w.get(g.player, .health).?.shield > 120);
    try std.testing.expect(g.w.get(g.player, .stats).?.ms > base_ms * 1.10);
}

test "milio R telegraphs during windup, heals/shields/cleanses CC, and passive empowers attacks" {
    const g = try c.testDuel(.milio);
    defer g.destroy();

    const foe = g.heroes[1][0];
    const ally = g.heroes[0][1];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.teleport(ally, .{ .x = 6600, .y = 7000 });
    g.tick();

    g.giveGold(g.player, 5000, null);
    g.command(g.player, .{ .buy = .rabadons });
    c.runSim(g, 0.05);

    g.w.get(g.player, .hero).?.mp = g.w.get(g.player, .stats).?.mp;
    // Apply root/slow to Milio and stun to ally, then cast R.
    _ = c.effect.applyCc(g, foe, g.player, .root, 3.0, 0);
    _ = c.effect.applyCc(g, foe, g.player, .slow, 3.0, 0.5);
    _ = c.effect.applyCc(g, foe, ally, .stun, 3.0, 0);
    try std.testing.expect(g.w.get(g.player, .buffs).?.has(.root));
    try std.testing.expect(g.w.get(ally, .buffs).?.has(.stun));

    g.command(g.player, .{ .cast = .{ .slot = 3, .at = c.posOf(g, g.player) } });
    c.runSim(g, 0.15); // mid-windup -> telegraph_ring active
    var saw_r_ring = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == r_range) {
        saw_r_ring = true;
    };
    try std.testing.expect(saw_r_ring);

    c.runSim(g, 0.45);
    try std.testing.expect(!g.w.get(g.player, .buffs).?.has(.root));
    try std.testing.expect(!g.w.get(g.player, .buffs).?.has(.slow));
    try std.testing.expect(!g.w.get(ally, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(g.player, .health).?.shield > 400);
    try std.testing.expect(g.w.get(ally, .health).?.shield > 400);

    // Trigger Firesmith via Q hit, then verify empoweredAttack becomes active.
    g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.7);
    g.command(g.player, .stop);
    const h = g.w.get(g.player, .hero).?;
    try std.testing.expect(empoweredAttack(g, g.player, h));
    const mod = modifyBasicAttack(g, g.player, h, foe);
    try std.testing.expect(mod.magic_bonus > 10);
}
