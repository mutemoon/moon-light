//! Jayce, the Defender of Tomorrow — dual-form Hammer (melee) / Cannon (ranged) transformer.
const c = @import("common.zig");
const std = c.std;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const style = @import("../../style.zig");

const hammer_q_range: f32 = 600;
const hammer_q_radius: f32 = 300;
const hammer_q_speed: f32 = 1150;
const hammer_q_arc_h: f32 = 2.5;
const hammer_q_slow_dur: f32 = 2.0;

const hammer_w_dur: f32 = 4.0;
const hammer_w_radius: f32 = 350;

const hammer_e_range: f32 = 240;
const hammer_e_knockback: f32 = 600;

const cannon_q_range: f32 = 1050;
const cannon_q_speed: f32 = 1450;
const cannon_q_width: f32 = 60;
const cannon_q_explode: f32 = 175;

const cannon_q_boost_range: f32 = 1600;
const cannon_q_boost_speed: f32 = 2350;
const cannon_q_boost_explode: f32 = 250;
const cannon_q_boost_mult: f32 = 1.4;

const cannon_w_dur: f32 = 4.0;
const cannon_w_charges: u8 = 3;

const gate_range: f32 = 650;
const gate_half_width: f32 = 200;
const gate_dur: f32 = 4.0;
const gate_ms_dur: f32 = 3.0;

const capacitor_dur: f32 = 0.75;
const capacitor_ms: f32 = 40;
const transform_empower_dur: f32 = 5.0;

pub const def: data.HeroDef = .{
    .name = "Jayce",
    .title = "未来守护者",
    .role = "战士",
    .lore = "海克斯科技锤炮双形态战士，以远程炮击消耗并在近战重锤间切换压制。",
    .passive = .{
        "海克斯科技电容",
        "切换墨丘利之锤或墨丘利之炮时，获得0.75秒幽灵状态与40额外移动速度。",
    },
    .base = .{
        .hp = 620,
        .mp = 375,
        .hp_regen = 6.0,
        .mp_regen = 6.0,
        .ad = 59,
        .armor = 22,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 335,
        .range = 125,
    },
    .per = .{
        .hp = 109,
        .mp = 45,
        .hp_regen = 0.6,
        .mp_regen = 0.8,
        .ad = 4.25,
        .armor = 5.0,
        .mr = 1.3,
        .as_pct = 0.03,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{
        .dorans_blade,
        .eclipse,
        .ionian_boots,
        .spear_shojin,
        .black_cleaver,
        .deaths_dance,
        .steraks_gage,
    },
    // Form 0: Mercury Hammer (melee)
    .abilities = .{
        .{
            .name = "天空之极限",
            .desc = "跃向目标并重砸地面，造成物理伤害并减速敌人2秒。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 16,
            .cd_per = 2.5,
            .mana = 40,
            .dmg = 60,
            .dmg_per = 50,
            .ad = 1.35,
            .dtype = .physical,
            .range = hammer_q_range,
            .radius = hammer_q_radius,
            .speed = hammer_q_speed,
            .windup = 0.05,
            .recover = 0.15,
            .cc = .slow,
            .cc_amt = 0.35,
            .cc_dur = hammer_q_slow_dur,
        },
        .{
            .name = "闪电领域",
            .desc = "被动：锤形态普攻命中回复法力；主动：4秒内以电弧灼烧周围敌人。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 10,
            .mana = 40,
            .dmg = 35,
            .dmg_per = 15,
            .ap = 0.25,
            .dtype = .magic,
            .radius = hammer_w_radius,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "雷霆一击",
            .desc = "猛击敌人造成最大生命值魔法伤害并击退600单位。",
            .kind = .special,
            .style = .sunder,
            .cd = 20,
            .cd_per = 2.0,
            .mana = 55,
            .dmg = 0,
            .ad = 1.0,
            .dtype = .magic,
            .range = hammer_e_range,
            .windup = 0.25,
            .recover = 0.1,
            .push = hammer_e_knockback,
        },
        .{
            .name = "变形：墨丘利之炮",
            .desc = "切换至炮形态获得500射程，强化下次普攻削减目标20%-35%双抗。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 6,
            .mana = 0,
            .windup = 0,
            .recover = 0,
        },
    },
    // Form 1: Mercury Cannon (ranged)
    .alt_abilities = .{
        .{
            .name = "电能震荡",
            .desc = "发射引爆电球；穿过加速之门时提升速度、射程、范围与40%伤害。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 8,
            .mana = 60,
            .dmg = 55,
            .dmg_per = 55,
            .ad = 1.2,
            .dtype = .physical,
            .range = cannon_q_range,
            .radius = cannon_q_width,
            .explode = cannon_q_explode,
            .speed = cannon_q_speed,
            .windup = 0.2,
            .recover = 0.1,
        },
        .{
            .name = "超能电荷",
            .desc = "下3次普攻攻速达到上限并造成70%-102%攻击力伤害。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 13,
            .cd_per = 1.6,
            .mana = 40,
            .windup = 0,
            .recover = 0,
            .buff_dur = cannon_w_dur,
        },
        .{
            .name = "加速之门",
            .desc = "部署持续4秒的能量门，加速通过的友军并强化电能震荡。",
            .kind = .special,
            .style = .wall_field,
            .cd = 16,
            .mana = 50,
            .range = gate_range,
            .radius = gate_half_width,
            .windup = 0,
            .recover = 0,
            .buff_dur = gate_dur,
        },
        .{
            .name = "变形：墨丘利之锤",
            .desc = "切换至锤形态，强化下次普攻额外造成魔法伤害。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 6,
            .mana = 0,
            .windup = 0,
            .recover = 0,
        },
    },
    .alt_form = .{
        .range_delta = 375,
        .proj_speed = 1800,
        .stats = .{},
    },
};

fn levelTier(level: u8) f32 {
    if (level >= 16) return 3;
    if (level >= 11) return 2;
    if (level >= 6) return 1;
    return 0;
}

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn resolveHammerSlam(g: *Game, e: Entity, h: *comp.Hero) void {
    const rank = h.kit.dyn.u[1];
    h.kit.dyn.u[1] = 0;
    if (rank == 0) return;

    const st = g.w.get(e, .stats).?.*;
    const pos = c.posOf(g, e);
    const a = &def.abilities[0];
    const dmg = 60.0 + 50.0 * @as(f32, @floatFromInt(rank - 1)) + 1.35 * bonusAd(h, st);
    const slow_amt = 0.35 + 0.05 * @as(f32, @floatFromInt(rank - 1));

    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = hammer_q_radius, .a = a, .src = e, .variant = 0 } });
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), pos, hammer_q_radius, .{});
    for (targets.slice()) |dst| {
        const tu = g.w.get(dst, .unit) orelse continue;
        const total = if (tu.kind.wild()) dmg + 10.0 else dmg;
        g.hit(.{ .src = e, .dst = dst, .amount = total, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
        _ = c.effect.applyCc(g, e, dst, .slow, hammer_q_slow_dur, slow_amt);
    }
}

fn boostShockBlast(p: *comp.Projectile) void {
    if (p.explode >= cannon_q_boost_explode) return;
    const ratio = p.left / @max(1.0, p.max_range);
    p.speed = cannon_q_boost_speed;
    p.dmg *= cannon_q_boost_mult;
    p.explode = cannon_q_boost_explode;
    p.max_range = cannon_q_boost_range;
    p.left = cannon_q_boost_range * ratio + (cannon_q_boost_range - cannon_q_range);
    p.size = 64;
    p.vfx_variant = 2;
}

fn rayCrossesGate(from: Vec2, to: Vec2, g0: Vec2, g1: Vec2) bool {
    return c.field.segSegDist(from, to, g0, g1) <= cannon_q_width + 20.0;
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    _ = slot;
    return h.spell.form;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *comp.Hero, slot: u8) void {
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);
    const dir = c.dirTo(pos, h.cast.at);
    if (h.spell.form == 0 and slot == 2) {
        const a = &def.abilities[2];
        g.fx(pos, .{
            .kind = .telegraph_rect,
            .dur = a.windup,
            .radius = hammer_e_range,
            .width = 95.0,
            .dir = dir.angle(),
            .to = pos.add(dir.mul(hammer_e_range)),
            .team = team,
            .color = a.color,
        });
    } else if (h.spell.form == 1 and slot == 0) {
        const a = &def.alt_abilities.?[0];
        const d = c.dynConst(h);
        const end_normal = pos.add(dir.mul(cannon_q_range));
        const boosted = d.f[4] > 0 and rayCrossesGate(pos, end_normal, d.pt[0], d.pt[1]);
        const q_range = if (boosted) cannon_q_boost_range else cannon_q_range;
        g.fx(pos, .{
            .kind = .telegraph_rect,
            .dur = a.windup,
            .radius = q_range,
            .width = cannon_q_width,
            .dir = dir.angle(),
            .to = pos.add(dir.mul(q_range)),
            .team = team,
            .color = a.color,
        });
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    // Jayce begins with Transform R available from level 1.
    if (h.rank[3] == 0) h.rank[3] = 1;
    const d = c.dyn(h);
    d.u[7] = h.spell.form;

    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - c.dt);
    if (d.f[3] > 0) {
        d.f[3] = @max(0.0, d.f[3] - c.dt);
        if (d.f[3] <= 0) d.u[2] = 0;
    }
    if (d.f[5] > 0) {
        d.f[5] = @max(0.0, d.f[5] - c.dt);
        if (d.f[5] <= 0) d.u[4] = 0;
    }

    // Track active Cannon Q Shock Blast so it detonates cleanly at max range if no unit was struck.
    if (!d.ent[0].isNone()) {
        if (g.w.get(d.ent[0], .proj)) |pr| {
            d.pt[3] = c.posOf(g, d.ent[0]);
            d.f[6] = pr.dmg;
            d.f[7] = pr.explode;
            d.f[8] = pr.dir.angle();
            d.f[9] = @floatFromInt(pr.vfx_variant);
            d.f[10] = pr.left;
        } else {
            const q_def = &def.alt_abilities.?[0];
            var exploded = false;
            for (g.events.items) |ev| {
                if (ev == .area and ev.area.src.eql(e) and ev.area.a == q_def) {
                    exploded = true;
                    break;
                }
            }
            if (!exploded and d.f[10] <= cannon_q_boost_speed * c.dt * 1.5 and d.f[7] > 0) {
                const variant: u8 = if (d.f[9] >= 1.5) 2 else 1;
                g.emit(.{ .area = .{ .p = d.pt[3], .dir = d.f[8], .radius = d.f[7], .a = q_def, .src = e, .variant = variant } });
                _ = c.circleHit(g, e, d.pt[3], d.f[7], q_def, d.f[6], .none, 0, 0, .{});
            }
            d.ent[0] = .none;
        }
    }

    // Hammer Q landing AoE slam once dash finishes.
    if (d.u[1] > 0) {
        if (g.w.get(e, .mover)) |m| {
            if (m.dash_t <= 0) resolveHammerSlam(g, e, h);
        } else {
            resolveHammerSlam(g, e, h);
        }
    }

    // Hammer W active aura ticks every 1s for 4s around Jayce.
    if (d.f[1] > 0) {
        d.f[1] = @max(0.0, d.f[1] - c.dt);
        d.f[2] -= c.dt;
        if (d.f[2] <= 0) {
            d.f[2] += 1.0;
            const rank = @max(@as(u8, 1), d.u[0]);
            const st = g.w.get(e, .stats).?.*;
            const dmg = 35.0 + 15.0 * @as(f32, @floatFromInt(rank - 1)) + 0.25 * st.ap;
            const pos = c.posOf(g, e);
            const a = &def.abilities[1];
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = hammer_w_radius, .a = a, .src = e, .variant = 0 } });
            _ = c.circleHit(g, e, pos, hammer_w_radius, a, dmg, .none, 0, 0, .{});
        }
    }

    // Cannon E Acceleration Gate: speed allies and empower Shock Blast orbs passing through.
    if (d.f[4] > 0) {
        d.f[4] = @max(0.0, d.f[4] - c.dt);
        const my_team = c.teamOf(g, e);
        const ms_rank = @max(@as(u8, 1), d.u[6]);
        const ms_bonus = 0.30 + 0.05 * @as(f32, @floatFromInt(ms_rank - 1));
        for (g.heroes[my_team]) |ally| {
            if (g.aliveUnit(ally) == null) continue;
            const ap = c.posOf(g, ally);
            if (Vec2.segDist(ap, d.pt[0], d.pt[1]) <= 95.0) {
                if (g.w.get(ally, .buffs)) |b| {
                    b.add(.{ .kind = .ms, .value = ms_bonus, .time = gate_ms_dur, .dur = gate_ms_dur });
                }
            }
        }
        var pq = g.w.query(&.{ .proj, .pos });
        while (pq.next()) |pr| {
            const p = pr.get(.proj);
            const cannon_q_def: ?*const data.Ability = if (data.hero(h.kind).alt_abilities != null) &data.hero(h.kind).alt_abilities.?[0] else null;
            if (!p.src.eql(e) or cannon_q_def == null or p.ability != cannon_q_def.?) continue;
            const pp = pr.get(.pos).p;
            if (Vec2.segDist(pp, d.pt[0], d.pt[1]) <= p.width + 65.0) {
                if (p.vfx_variant != 2) {
                    boostShockBlast(p);
                    g.fx(pp, .{ .kind = .ring, .dur = 0.22, .radius = 105, .color = style.vfx_pal.violet });
                }
            }
        }
    }
}

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (d.u[4] > 0 and d.f[5] > 0) {
        s.as_pct += 3.0;
    }
}

pub fn ghost(h: *const comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}

pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return h.spell.form == 0 and slot == 1;
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const comp.Hero) bool {
    const d = c.dynConst(h);
    return (d.u[2] > 0 and d.f[3] > 0) or (d.u[4] > 0 and d.f[5] > 0);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    var mod: c.kit_api.BasicAttackMod = .{};

    // Cannon W Hyper Charge modifies the next 3 attacks' AD scaling.
    if (d.u[4] > 0 and d.f[5] > 0) {
        d.u[4] -= 1;
        if (d.u[4] == 0) d.f[5] = 0;
        const w_rank = @max(@as(u8, 1), d.u[5]);
        const mult = 0.70 + 0.08 * @as(f32, @floatFromInt(w_rank - 1));
        mod.bonus += st.ad * (mult - 1.0);
        mod.hit_style = .bolt_phys;
        mod.vfx_slot = 1;
        mod.vfx_variant = 1;
    }

    // Transform swap empowered attack.
    if (d.u[2] > 0 and d.f[3] > 0) {
        d.u[2] = 0;
        d.f[3] = 0;
        const tier = levelTier(h.level);
        if (h.spell.form == 0) {
            if (g.w.get(target, .unit)) |tu| if (!tu.kind.structure()) {
                mod.magic_bonus += 25.0 + 40.0 * tier + 0.25 * st.ap;
                mod.hit_style = .sunder;
            };
        } else {
            // Cannon projectile will apply Armor/MR shred on impact in onDamageDealt.
            d.u[3] = 1;
            mod.hit_style = .bolt_magic;
            if (mod.vfx_slot >= 4) {
                mod.vfx_slot = 3;
                mod.vfx_variant = 0;
            }
        }
    }

    return mod;
}

pub fn onBasicAttack(g: *Game, e: Entity, _: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    // Hammer W passive: basic attacks in Hammer form restore mana.
    if (h.spell.form == 0 and h.rank[1] > 0) {
        const st = g.w.get(e, .stats).?.*;
        const restore = 15.0 + 2.0 * @as(f32, @floatFromInt(h.rank[1] - 1));
        h.mp = @min(st.mp, h.mp + restore);
    }
}

pub fn onDamageDealt(g: *Game, _: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, _: f32, flags: comp.DamageFlags) void {
    const d = c.dyn(h);
    if (flags.basic and d.u[3] > 0) {
        d.u[3] = 0;
        if (!tu.kind.structure()) {
            const tier = levelTier(h.level);
            const shred_frac = 0.20 + 0.05 * tier;
            if (g.w.get(dst, .stats)) |dst_st| {
                if (g.w.get(dst, .buffs)) |b| {
                    b.add(.{
                        .kind = .stats,
                        .stats = .{
                            .armor = -(dst_st.armor * shred_frac),
                            .mr = -(dst_st.mr * shred_frac),
                        },
                        .time = 5.0,
                    });
                }
            }
        }
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, _: ?Vec2) bool {
    if (h.spell.form == 0 and slot == 0) {
        if (g.w.get(e, .buffs)) |b| if (c.effect.blocksDash(b)) return false;
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    // Slot 3 (R): Transform between Mercury Hammer (0) and Mercury Cannon (1).
    if (ctx.slot == 3) {
        c.spellbook.toggleForm(g, e);
        const r_cd = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
        h.cd[3] = r_cd;
        h.cd_max[3] = r_cd;
        // Hextech Capacitor: +40 MS and ghosting for 0.75s, plus empower next basic attack.
        if (g.w.get(e, .buffs)) |b| {
            b.add(.{ .kind = .stats, .stats = .{ .ms = capacitor_ms }, .time = capacitor_dur });
        }
        d.f[0] = capacitor_dur;
        d.u[2] = if (h.spell.form == 0) 1 else 2;
        d.u[7] = h.spell.form;
        d.f[3] = transform_empower_dur;
        return;
    }

    if (h.spell.form == 0) {
        // Form 0: Mercury Hammer
        switch (ctx.slot) {
            0 => {
                // Q: To the Skies!
                const enemy = c.nearestEnemy(g, e, ctx.cursor, 180);
                const dest = if (!enemy.isNone() and c.posOf(g, enemy).dist(pos) <= hammer_q_range)
                    c.posOf(g, enemy)
                else
                    pos.add(c.dirTo(pos, ctx.cursor).mul(@min(pos.dist(ctx.cursor), hammer_q_range)));

                d.u[1] = ctx.spell.rank;
                if (!c.effect.dashUnit(g, e, .{
                    .cursor = dest,
                    .range = hammer_q_range,
                    .speed = hammer_q_speed,
                    .slot = 255,
                    .wall_mode = .cross_if_landable,
                    .arc_h = hammer_q_arc_h,
                })) {
                    resolveHammerSlam(g, e, h);
                }
            },
            1 => {
                // W: Lightning Field
                d.u[0] = ctx.spell.rank;
                d.f[1] = hammer_w_dur;
                d.f[2] = 0; // immediate first tick on next tick()
                g.fields.clearSlot(g, e, 1);
                if (g.fields.spawnGroundZone(e, team, pos, hammer_w_radius, hammer_w_dur, 0, 0, .magic)) |fidx| {
                    g.fields.list[fidx].follow_owner = true;
                    g.fields.list[fidx].slot = 1;
                }
            },
            2 => {
                // E: Thundering Blow
                var tgt = c.nearestEnemy(g, e, ctx.cursor, 180);
                if (tgt.isNone() or c.posOf(g, tgt).dist(pos) > hammer_e_range + 60.0) {
                    tgt = c.nearestEnemy(g, e, pos, hammer_e_range + 40.0);
                }
                if (tgt.isNone()) return;
                const tu = g.w.get(tgt, .unit) orelse return;
                const thp = g.w.get(tgt, .health) orelse return;
                const pct: f32 = switch (ctx.spell.rank) {
                    1 => 0.08,
                    2 => 0.10,
                    3 => 0.13,
                    4 => 0.16,
                    else => 0.19,
                };
                var dmg = thp.max * pct + bonusAd(h, ctx.stats);
                if (tu.kind.wild()) {
                    const cap = 100.0 + 100.0 * @as(f32, @floatFromInt(ctx.spell.rank));
                    dmg = @min(dmg, cap);
                }
                g.hit(.{ .src = e, .dst = tgt, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
                _ = c.effect.applyCc(g, e, tgt, .knockup, 0.4, 0);
                c.effect.displaceUnit(g, tgt, pos, hammer_e_knockback);
                g.emit(.{ .area = .{ .p = c.posOf(g, tgt), .dir = c.dirTo(pos, c.posOf(g, tgt)).angle(), .radius = 160, .a = ctx.spell.def, .src = e, .push = hammer_e_knockback, .variant = 0 } });
            },
            else => {},
        }
    } else {
        // Form 1: Mercury Cannon
        switch (ctx.slot) {
            0 => {
                // Q: Shock Blast (spawns normal; boosts mid-flight when crossing Acceleration Gate)
                const dir = c.dirTo(pos, ctx.cursor);
                const base_dmg = 55.0 + 55.0 * @as(f32, @floatFromInt(ctx.spell.rank - 1)) + 1.20 * bonusAd(h, ctx.stats);

                const u_rad = if (g.w.get(e, .unit)) |u| u.radius else 0;
                const start_p = pos.add(dir.mul(u_rad));
                const q_e = c.projectile.spawnLinear(g, .{
                    .src = e,
                    .team = team,
                    .start = start_p,
                    .dir = dir,
                    .speed = cannon_q_speed,
                    .range = cannon_q_range,
                    .width = cannon_q_width,
                    .dmg = base_dmg,
                    .dtype = .physical,
                    .pierce = false,
                    .explode = cannon_q_explode,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .size = 42,
                    .vfx_slot = 0,
                    .vfx_variant = 1,
                });
                d.ent[0] = q_e;
                d.pt[3] = start_p;
                d.f[6] = base_dmg;
                d.f[7] = cannon_q_explode;
                d.f[8] = dir.angle();
                d.f[9] = 1.0;
                d.f[10] = cannon_q_range;
            },
            1 => {
                // W: Hyper Charge
                d.u[4] = cannon_w_charges;
                d.u[5] = ctx.spell.rank;
                d.f[5] = cannon_w_dur;
                if (g.w.get(e, .attack)) |at| at.cd = 0;
            },
            2 => {
                // E: Acceleration Gate
                const to = ctx.cursor.sub(pos);
                const dir = to.norm();
                const dist = @min(to.len(), gate_range);
                const center = pos.add(dir.mul(dist));
                const perp = Vec2.init(-dir.y, dir.x);
                d.pt[0] = center.sub(perp.mul(gate_half_width));
                d.pt[1] = center.add(perp.mul(gate_half_width));
                d.pt[2] = center;
                d.f[4] = gate_dur;
                d.u[6] = ctx.spell.rank;
                g.fields.clearSlot(g, e, 2);
                if (g.fields.spawnGroundZone(e, team, d.pt[0], gate_half_width, gate_dur, 0, 0, .magic)) |fidx| {
                    g.fields.list[fidx].shape = .segment;
                    g.fields.list[fidx].p2 = d.pt[1];
                    g.fields.list[fidx].half_width = 75.0;
                    g.fields.list[fidx].slot = 2;
                }
            },
            else => {},
        }
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = a;
    _ = ehp;
    const aim_p = tp.add(vel.mul(0.2));
    if (h.spell.form == 0) {
        // Hammer: Q gap-close, W aura, E knockback/finisher, R to Cannon if enemy far away.
        if (slot == 0 and dist <= hammer_q_range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = aim_p } });
            return true;
        }
        if (slot == 1 and dist <= hammer_w_radius * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        }
        if (slot == 2 and dist <= hammer_e_range + 40) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        }
        if (slot == 3 and dist > hammer_q_range and dist <= cannon_q_range) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        }
    } else {
        // Cannon: E gate in front of self, Q Shock Blast, W Hyper Charge in AA range, R to Hammer when close.
        if (slot == 2 and dist <= cannon_q_boost_range * 0.85 and h.cd[0] <= 0.5) {
            const gate_p = p.add(c.dirTo(p, aim_p).mul(160));
            g.command(e, .{ .cast = .{ .slot = 2, .at = gate_p } });
            return true;
        }
        if (slot == 0 and dist <= cannon_q_boost_range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = aim_p } });
            return true;
        }
        if (slot == 1 and dist <= st.range + 60) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        }
        if (slot == 3 and dist <= 420) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = p } });
            return true;
        }
    }
    return false;
}

test "jayce kit" {
    if (!@hasField(data.HeroKind, "jayce")) {
        try std.testing.expect(def.alt_abilities != null);
        try std.testing.expect(def.alt_form != null);
        try std.testing.expectEqual(@as(f32, 0), def.projectile_speed);
        try std.testing.expectEqual(@as(f32, 375), def.alt_form.?.range_delta);
        try std.testing.expectEqual(@as(f32, 1800), def.alt_form.?.proj_speed);
        return;
    }

    const g = try c.testDuel(@field(data.HeroKind, "jayce"));
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();
    const hp_foe = g.w.get(foe, .health).?;
    const start_hp = hp_foe.hp;
    const h = g.w.get(p, .hero).?;

    // Starts in Hammer form (melee range 125).
    try std.testing.expectEqual(@as(u8, 0), h.spell.form);
    try std.testing.expectEqual(@as(u8, 0), castVariant(h, 0));
    try std.testing.expectEqual(@as(f32, 125), g.w.get(p, .stats).?.range);

    // Swap to Cannon form via R -> range 500, proj_speed 1800, ghost active, Cannon empower glow (u[2] == 2).
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 0.2);
    try std.testing.expectEqual(@as(u8, 1), h.spell.form);
    try std.testing.expectEqual(@as(u8, 1), castVariant(h, 0));
    try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.u[2]);
    try std.testing.expect(ghost(h));
    try std.testing.expectEqual(@as(f32, 500), g.w.get(p, .stats).?.range);
    try std.testing.expectEqual(@as(f32, 1800), g.w.get(p, .attack).?.proj_speed);

    // Normal Cannon Q without Gate has vfx_variant == 1.
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 7300, .y = 7000 });
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7300, .y = 7000 } } });
    c.runSim(g, 0.25);
    var saw_normal_q = false;
    var pq0 = g.w.query(&.{.proj});
    while (pq0.next()) |pr| {
        const qp = pr.get(.proj);
        if (qp.src.eql(p) and qp.vfx_slot == 0 and qp.vfx_variant == 1) saw_normal_q = true;
    }
    try std.testing.expect(saw_normal_q);
    c.runSim(g, 0.7);
    h.cd[0] = 0;

    // Cannon E (Acceleration Gate) spawns .segment field in slot 2 + Cannon Q (Shock Blast) gets vfx_variant == 2 through gate.
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 7700, .y = 7000 });
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6650, .y = 7000 } } });
    c.runSim(g, 0.1);
    var saw_gate = false;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 2 and f.shape == .segment) saw_gate = true;
    }
    try std.testing.expect(saw_gate);

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7700, .y = 7000 } } });
    c.runSim(g, 0.25);
    var saw_boosted_q = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        const qp = pr.get(.proj);
        if (qp.src.eql(p) and qp.vfx_slot == 0 and qp.vfx_variant == 2) saw_boosted_q = true;
    }
    try std.testing.expect(saw_boosted_q);
    c.runSim(g, 0.8);
    try std.testing.expect(hp_foe.hp < start_hp);

    // Cannon W (Hyper Charge) sets 3 empowered attacks with vfx_slot = 1, vfx_variant = 1.
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    g.tick();
    try std.testing.expect(empoweredAttack(g, p, h));
    try std.testing.expectEqual(@as(u8, 3), h.kit.dyn.u[4]);
    const w_mod = modifyBasicAttack(g, p, h, foe);
    try std.testing.expectEqual(@as(u8, 1), w_mod.vfx_slot);
    try std.testing.expectEqual(@as(u8, 1), w_mod.vfx_variant);

    // Wait for R CD, swap back to Hammer (u[2] == 1), test Hammer Q arc_h + W follow_owner field + E knockback.
    c.runSim(g, 6.0);
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, p) } });
    c.runSim(g, 0.2);
    try std.testing.expectEqual(@as(u8, 0), h.spell.form);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[2]);

    g.teleport(p, .{ .x = 6950, .y = 6950 });
    g.teleport(foe, .{ .x = 7100, .y = 7100 });
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 7100, .y = 7100 } } });
    c.runSim(g, 0.1);
    try std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 1.0);
    g.command(p, .{ .cast = .{ .slot = 1, .at = c.posOf(g, p) } });
    c.runSim(g, 0.25);
    var saw_w_field = false;
    for (&g.fields.list) |*f| {
        if (f.kind == .ground_zone and f.owner.eql(p) and f.slot == 1 and f.follow_owner) saw_w_field = true;
    }
    try std.testing.expect(saw_w_field);
    c.runSim(g, 0.55);
    const pre_e_dist = c.posOf(g, p).dist(c.posOf(g, foe));
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.65);
    try std.testing.expect(c.posOf(g, p).dist(c.posOf(g, foe)) > pre_e_dist + 200.0);
}
