//! Gangplank (普朗克) — The Saltwater Scourge: Trial by Fire, Parrrley, citrus cleanse, Powder Kegs, and Cannon Barrage.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const passive_cd: f32 = 15.0;
const passive_dur: f32 = 2.0;
const q_range: f32 = 625;
const q_speed: f32 = 2600;
const e_range: f32 = 1000;
const e_radius: f32 = 360;
const e_dur: f32 = 25.0;
const r_range: f32 = 25000;
const r_radius: f32 = 580;
const r_dur: f32 = 8.0;
const r_waves: f32 = 12.0;

// dyn layout:
// f[0]    : Trial by Fire static cooldown (15s, reset on keg detonation)
// f[1]    : Active Trial by Fire true-damage burn remaining duration (2s)
// f[2]    : Active Trial by Fire true-damage per second
// f[3]    : Q kill-looting credit timer (Parrrley projectile)
// f[4]    : Barrel kill-looting credit timer (Q-detonated Powder Keg)
// u[0]    : Charges initialized flag (0 -> 1)
// u[1]    : Pending walk-to-barrel flag (1 = moving toward barrel at pt[0])
// ent[0]  : Active Trial by Fire burn target
// ent[1]  : Last Q homing target
// pt[0]   : Target barrel position for pending melee barrel attack
// perm_u  : Silver Serpents count

pub const def: data.HeroDef = .{
    .name = "Gangplank",
    .title = "海洋之灾",
    .role = "战士",
    .lore = "盘踞比尔吉沃特的狠辣船长，以火药桶连锁爆破战场，并用加农炮弹幕支援全图。",
    .passive = .{ "火药试炼", "周期性强化近战普攻，在2秒内造成额外真实伤害并获得移速加成；引爆火药桶立即重置冷却。" },
    .base = .{
        .hp = 630,
        .mp = 280,
        .hp_regen = 1.2,
        .mp_regen = 1.6,
        .ad = 64,
        .armor = 31,
        .mr = 32,
        .attack_speed = 0.658,
        .ms = 345,
        .range = 125,
    },
    .per = .{
        .hp = 119,
        .hp_regen = 0.124,
        .mp = 62.2,
        .mp_regen = 0.146,
        .ad = 4.35,
        .armor = 4.89,
        .mr = 2.13,
        .as_pct = 0.032,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .trinity_force, .ionian_boots, .infinity_edge, .spear_shojin, .deaths_dance, .steraks_gage },
    .abilities = .{
        .{
            .name = "枪火谈判",
            .desc = "发射可暴击并触发攻击特效的子弹造成10–130(+100%AD)物理伤害；击杀目标掠夺额外金币与银蛇币，可引爆火药桶。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 4,
            .mana = 50,
            .dmg = 10,
            .dmg_per = 30,
            .ad = 1.0,
            .dtype = .physical,
            .range = q_range,
            .radius = 35,
            .speed = q_speed,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "坏血病疗法",
            .desc = "大口吞食柑橘，立即解除自身所有控制效果并回复45–145(+90%AP)(+13%已损失生命值)生命值。",
            .kind = .special,
            .style = .mend,
            .cd = 22,
            .cd_per = 2,
            .mana = 60,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "火药桶",
            .desc = "放置持续25秒的火药桶（最多3层充能）；由普朗克引爆时连锁爆炸，忽略40%护甲、减速40–80%并对英雄造成额外伤害。",
            .kind = .special,
            .style = .zone_phys,
            .cd = 0.25,
            .mana = 0,
            .range = e_range,
            .radius = e_radius,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "加农炮弹幕",
            .desc = "在全地图任意位置召唤持续8秒的12波加农炮轰炸，每波造成40–100(+10%AP)魔法伤害并减速30%。",
            .kind = .special,
            .style = .ult_control,
            .cd = 160,
            .cd_per = 20,
            .mana = 100,
            .dmg = 40,
            .dmg_per = 30,
            .ap = 0.1,
            .dtype = .magic,
            .range = r_range,
            .radius = r_radius,
            .windup = 0.25,
            .recover = 0.05,
        },
    },
};

fn ensureCharges(h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0 or h.spell.charges[2].max <= 1) {
        d.u[0] = 1;
        c.spellbook.initCharges(h, 2, 3, 14.0, 3);
    }
}

fn bonusAd(h: *const comp.Hero, st: data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn passiveMs(level: u8) f32 {
    return c.effect.levelLerp(level, 0.15, 0.3176);
}

fn grantTrialMs(g: *Game, e: Entity, level: u8) void {
    if (g.w.get(e, .buffs)) |b| {
        b.add(.{ .kind = .ms, .value = passiveMs(level), .time = passive_dur });
    }
}

fn cleanseAndHeal(g: *Game, e: Entity, h: *const comp.Hero) void {
    const b = g.w.get(e, .buffs) orelse return;
    const cc_kinds = [_]comp.BuffKind{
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
    for (cc_kinds) |k| b.remove(k);

    const hp = g.w.get(e, .health) orelse return;
    const st = g.w.get(e, .stats).?.*;
    const rank_idx = c.rankIdx(h.rank[1], 5);
    const flat: f32 = 45.0 + 25.0 * @as(f32, @floatFromInt(rank_idx));
    const missing = @max(0.0, hp.max - hp.hp);
    const heal_amt = flat + 0.90 * st.ap + 0.13 * missing;
    _ = c.effect.healUnit(g, e, e, heal_amt);
}

fn armorIgnoreScale(src_st: data.Stats, dst_st: data.Stats) f32 {
    const normal_resist = @max(0.0, dst_st.armor * (1.0 - src_st.armor_pen) - src_st.lethality);
    const ignored_resist = @max(0.0, dst_st.armor * (1.0 - src_st.armor_pen) * 0.60 - src_st.lethality);
    return (100.0 + normal_resist) / (100.0 + ignored_resist);
}

fn detonateKeg(g: *Game, e: Entity, h: *comp.Hero, idx: usize, trigger_dmg: f32, via_q: bool) void {
    const d = c.dyn(h);
    const st = g.w.get(e, .stats).?.*;
    const e_rank = h.rank[2];
    const hero_bonus: f32 = if (e_rank > 0) 75.0 + 20.0 * @as(f32, @floatFromInt(c.rankIdx(e_rank, 5))) else 0.0;
    const slow_amt: f32 = if (e_rank > 0) 0.40 + 0.10 * @as(f32, @floatFromInt(c.rankIdx(e_rank, 5))) else 0.40;
    const a = &def.abilities[2];

    const bp = g.fields.list[idx].p;
    const start_len = g.damage.items.len;
    g.fields.detonateBarrel(g, idx, e, trigger_dmg);
    for (g.damage.items[start_len..]) |*ev| {
        const tu = g.w.get(ev.dst, .unit) orelse continue;
        if (tu.kind == .hero) ev.amount += hero_bonus;
        if (g.w.get(ev.dst, .stats)) |dst_st| {
            ev.amount *= armorIgnoreScale(st, dst_st.*);
        }
        ev.style = a.style;
        _ = c.effect.applyCc(g, e, ev.dst, .slow, 2.0, slow_amt);
    }

    // Visual burst at detonation site.
    g.emit(.{ .area = .{ .p = bp, .dir = 0, .radius = e_radius, .a = a, .src = e } });

    // Destroying a Powder Keg resets Trial by Fire cooldown and grants its MS burst.
    d.f[0] = 0;
    grantTrialMs(g, e, h.level);
    if (via_q) d.f[4] = 0.25;
}

fn hitBarrel(g: *Game, e: Entity, h: *comp.Hero, idx: usize, trigger_dmg: f32, via_q: bool) void {
    if (idx >= g.fields.list.len) return;
    const b = &g.fields.list[idx];
    if (b.kind != .barrel) return;
    if (b.hp_ticks > 1) {
        b.hp_ticks -= 1;
        return;
    }
    detonateKeg(g, e, h, idx, trigger_dmg, via_q);
}

fn swingAtBarrel(g: *Game, e: Entity, h: *comp.Hero, idx: usize) void {
    const st = g.w.get(e, .stats).?.*;
    const at = g.w.get(e, .attack).?;
    const pos = g.w.get(e, .pos).?;
    const bp = g.fields.list[idx].p;
    pos.face = bp.sub(pos.p).angle();
    at.cd = st.attackPeriod();
    at.windup = 0;
    at.anim = 1.0;

    const sw = c.combat.swing(g, e, 0);
    hitBarrel(g, e, h, idx, sw.dmg, false);
}

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const r = h.rank[slot];
    if (slot == 0) return 50.0 - 5.0 * @as(f32, @floatFromInt(c.rankIdx(r, 5)));
    if (slot == 1) return 60.0 + 10.0 * @as(f32, @floatFromInt(c.rankIdx(r, 5)));
    return data.hero(h.kind).abilities[slot].mana;
}

pub fn empoweredAttack(h: *const comp.Hero) bool {
    return c.dynConst(h).f[0] <= 0;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[0] > 0) return;
    const tu = g.w.get(target, .unit) orelse return;
    const st = g.w.get(e, .stats).?.*;

    d.f[0] = passive_cd;
    grantTrialMs(g, e, h.level);

    const base_true = c.effect.levelLerp(h.level, 50.0, 273.53) + bonusAd(h, st);
    const total = if (tu.kind.structure()) base_true * 0.5 else base_true;
    d.ent[0] = target;
    d.f[1] = passive_dur;
    d.f[2] = total / passive_dur;
    if (!tu.kind.structure()) {
        if (g.w.get(target, .buffs)) |tb| {
            tb.add(.{ .kind = .burn, .value = 0, .time = passive_dur, .src = e });
        }
    }
}

pub fn onMoveOrder(g: *Game, e: Entity, p: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    const d = c.dyn(h);
    const b_idx = g.fields.findNearestBarrel(e, p, 95.0) orelse {
        d.u[1] = 0;
        return false;
    };
    const st = g.w.get(e, .stats).?.*;
    const at = g.w.get(e, .attack).?;
    const bp = g.fields.list[b_idx].p;
    if (c.posOf(g, e).dist(bp) <= st.range + 110.0 and at.cd <= 0) {
        d.u[1] = 0;
        swingAtBarrel(g, e, h, b_idx);
        return true;
    }
    d.u[1] = 1;
    d.pt[0] = bp;
    return false;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, _: Vec2) bool {
    // Allow Remove Scurvy to cleanse stun even while stunned.
    if (slot == 1) {
        const b = g.w.get(e, .buffs) orelse return false;
        if (c.effect.blocksCast(b) and c.abilities.ready(h, 1)) {
            const st = g.w.get(e, .stats).?.*;
            h.mp -= manaCost(h, 1);
            h.cd[1] = data.hero(h.kind).abilities[1].cooldown(h.rank[1], st);
            h.cd_max[1] = h.cd[1];
            cleanseAndHeal(g, e, h);
            return true;
        }
    }
    return false;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    ensureCharges(h);
    const d = c.dyn(h);
    if (d.f[0] > 0) d.f[0] = @max(0.0, d.f[0] - c.dt);
    if (d.f[3] > 0) d.f[3] = @max(0.0, d.f[3] - c.dt);
    if (d.f[4] > 0) d.f[4] = @max(0.0, d.f[4] - c.dt);

    // Trial by Fire true-damage DoT tick.
    if (d.f[1] > 0) {
        const tgt = d.ent[0];
        if (tgt.isNone() or g.aliveUnit(tgt) == null) {
            d.f[1] = 0;
            d.f[2] = 0;
            d.ent[0] = .none;
        } else {
            d.f[1] -= c.dt;
            g.hit(.{ .src = e, .dst = tgt, .amount = d.f[2] * c.dt, .dtype = .true_damage, .flags = .{ .proc = true } });
            if (d.f[1] <= 0) {
                d.f[1] = 0;
                d.f[2] = 0;
                d.ent[0] = .none;
            }
        }
    }

    // Pending melee walk to Powder Keg.
    if (d.u[1] == 1) {
        if (g.fields.findNearestBarrel(e, d.pt[0], 100.0)) |b_idx| {
            const st = g.w.get(e, .stats).?.*;
            const at = g.w.get(e, .attack).?;
            if (c.posOf(g, e).dist(g.fields.list[b_idx].p) <= st.range + 110.0 and at.cd <= 0) {
                d.u[1] = 0;
                if (g.w.get(e, .order)) |ord| ord.* = .{};
                if (g.w.get(e, .mover)) |mov| c.movement.stop(mov);
                swingAtBarrel(g, e, h, b_idx);
            }
        } else {
            d.u[1] = 0;
        }
    }

    // Cannon Barrage slow waves (+ Raise Morale ally MS if >= 500 Silver Serpents).
    const u = g.w.get(e, .unit).?;
    for (g.fields.list) |f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e)) continue;
        const enemies = c.effect.queryCircle(g, e, u.team, f.p, f.radius, .{});
        for (enemies.slice()) |dst| {
            _ = c.effect.applyCc(g, e, dst, .slow, 0.75, 0.30);
        }
        if (d.perm_u >= 500) {
            for (g.heroes[u.team]) |ally| {
                if (g.aliveUnit(ally) == null) continue;
                if (c.posOf(g, ally).dist(f.p) <= f.radius) {
                    if (g.w.get(ally, .buffs)) |ab| {
                        ab.add(.{ .kind = .ms, .value = 0.40, .time = 2.0 });
                    }
                }
            }
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    if (victim_kind.structure()) return;
    const d = c.dyn(kh);
    const via_q = (d.f[3] > 0 and victim.eql(d.ent[1])) or d.f[4] > 0;
    if (!via_q or kh.rank[0] == 0) return;

    const q_idx = c.rankIdx(kh.rank[0], 5);
    const bonus_gold: f32 = 3.0 + @as(f32, @floatFromInt(q_idx));
    const serpents: u16 = 4 + @as(u16, @intCast(q_idx));
    g.giveGold(killer, bonus_gold, c.posOf(g, victim));
    d.perm_u +|= serpents;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const u = g.w.get(e, .unit).?;
    const my_pos = c.posOf(g, e);
    const a = ctx.spell.def;
    const r = ctx.spell.rank;

    switch (ctx.spell.origin_slot) {
        0 => {
            // Q: Parrrley (shoot friendly barrel if closest at cursor, else homing/linear shot).
            const r_idx = c.rankIdx(r, 5);
            var q_dmg: f32 = 10.0 + 30.0 * @as(f32, @floatFromInt(r_idx)) + ctx.stats.ad;
            const is_crit = ctx.stats.crit > 0 and g.prng.random().float(f32) < ctx.stats.crit;
            if (is_crit) q_dmg *= (1.75 + ctx.stats.crit_dmg);

            const tgt = c.nearestEnemy(g, e, ctx.cursor, 240.0);
            const barrel_opt = g.fields.findNearestBarrel(e, ctx.cursor, 180.0);
            if (barrel_opt) |b_idx| {
                const bp = g.fields.list[b_idx].p;
                const barrel_in_range = bp.dist(my_pos) <= q_range + 65.0;
                const barrel_closer = tgt.isNone() or bp.dist(ctx.cursor) <= c.posOf(g, tgt).dist(ctx.cursor);
                if (barrel_in_range and barrel_closer) {
                    var barrel_dmg = q_dmg;
                    if (h.item.spellblade_t > 0 and (h.hasPassive(.trinity_force) or h.hasPassive(.sheen))) {
                        const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
                        const mult: f32 = if (h.hasPassive(.trinity_force)) 2.0 else 1.0;
                        h.item.spellblade_t = 0;
                        h.item.spellblade_cd = 1.5;
                        barrel_dmg += base_ad * mult;
                    }
                    g.emit(.{ .shot = .{ .src = e, .p = my_pos, .dir = bp.sub(my_pos).angle() } });
                    hitBarrel(g, e, h, b_idx, barrel_dmg, true);
                    return;
                }
            }

            d.f[3] = 0.6;
            if (!tgt.isNone() and c.posOf(g, tgt).dist(my_pos) <= q_range + 80.0) {
                d.ent[1] = tgt;
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = u.team,
                    .start = my_pos,
                    .target = tgt,
                    .speed = q_speed,
                    .dmg = q_dmg,
                    .dtype = .physical,
                    .flags = .{ .basic = true, .ability = true, .crit = is_crit },
                    .color = a.color,
                    .size = 20,
                });
            } else {
                d.ent[1] = .none;
                _ = c.fireBolt(g, e, ctx.cursor, a, q_dmg, q_speed, q_range, 35, false);
            }
        },
        1 => cleanseAndHeal(g, e, h),
        2 => {
            // E: Powder Keg.
            ensureCharges(h);
            const delta = ctx.cursor.sub(my_pos);
            const dist = @min(delta.len(), e_range);
            const place_p = g.nav.snap(my_pos.add(c.dirTo(my_pos, ctx.cursor).mul(dist)));
            const hp_ticks: u8 = if (h.level >= 13) 1 else 3;
            const decay: f32 = if (h.level >= 13) 0.5 else if (h.level >= 7) 1.0 else 2.0;
            if (g.fields.spawnBarrel(e, u.team, place_p, e_radius, e_dur, ctx.stats.ad, hp_ticks)) |idx| {
                g.fields.list[idx].tick_interval = decay;
            }
        },
        3 => {
            // R: Cannon Barrage (global 8s zone).
            const r_idx = c.rankIdx(r, 3);
            const wave_dmg: f32 = 40.0 + 30.0 * @as(f32, @floatFromInt(r_idx)) + 0.10 * ctx.stats.ap;
            const wave_count: f32 = if (d.perm_u >= 500) 18.0 else r_waves;
            _ = g.fields.spawnGroundZone(e, u.team, ctx.cursor, r_radius, r_dur, r_dur / wave_count, wave_dmg, .magic);
            g.emit(.{ .area = .{ .p = ctx.cursor, .dir = 0, .radius = r_radius, .a = a, .src = e } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    _ = a;
    _ = vel;
    const my_hp = g.w.get(e, .health) orelse return false;
    const b = g.w.get(e, .buffs) orelse return false;
    switch (slot) {
        1 => {
            const cced = b.has(.stun) or b.has(.root) or b.has(.slow) or b.has(.silence);
            if (cced or my_hp.hp < my_hp.max * 0.65) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                return true;
            }
        },
        2 => {
            if (h.spell.charges[2].charges > 0 and dist <= e_range * 0.9 and g.fields.findNearestBarrel(e, tp, e_radius * 0.85) == null) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
                return true;
            }
        },
        0 => {
            if (g.fields.findNearestBarrel(e, tp, e_radius * 0.9)) |b_idx| {
                const bp = g.fields.list[b_idx].p;
                if (bp.dist(p) <= q_range) {
                    g.command(e, .{ .cast = .{ .slot = 0, .at = bp } });
                    return true;
                }
            }
            if (dist <= q_range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
                return true;
            }
        },
        3 => {
            if (ehp.hp < ehp.max * 0.75 and dist <= 2400) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "gangplank kit" {
    if (!@hasField(data.HeroKind, "gangplank")) return error.SkipZigTest;
    const g = try c.testDuel(@field(data.HeroKind, "gangplank"));
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const start = c.posOf(g, p);
    const foe_pos = start.add(.{ .x = 300, .y = 0 });
    g.teleport(foe, foe_pos);

    const h = g.w.get(p, .hero).?;

    // E places a barrel with 3 charge bank initialized.
    g.command(p, .{ .cast = .{ .slot = 2, .at = foe_pos } });
    c.runSim(g, 0.35);
    try c.std.testing.expect(g.fields.findNearestBarrel(p, foe_pos, 100) != null);
    try c.std.testing.expectEqual(@as(u8, 2), h.spell.charges[2].charges);

    // Q shoots the friendly barrel, detonating it and damaging/slowing foe + resetting passive CD.
    h.kit.dyn.f[0] = 10.0;
    const hp_before_keg = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
    c.runSim(g, 0.35);
    try c.std.testing.expect(g.fields.findNearestBarrel(p, foe_pos, 100) == null);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_keg);
    try c.std.testing.expectEqual(@as(f32, 0), h.kit.dyn.f[0]);

    // W cleanses CC and heals.
    g.w.get(p, .health).?.hp = 400;
    _ = c.effect.applyCc(g, foe, p, .slow, 3.0, 0.5);
    try c.std.testing.expect(g.w.get(p, .buffs).?.has(.slow));
    g.command(p, .{ .cast = .{ .slot = 1, .at = start } });
    c.runSim(g, 0.35);
    try c.std.testing.expect(!g.w.get(p, .buffs).?.has(.slow));
    try c.std.testing.expect(g.w.get(p, .health).?.hp > 400);

    // R Cannon Barrage spawns global ground zone damaging foe across the map.
    const far_pos = start.add(.{ .x = 2500, .y = 0 });
    g.teleport(foe, far_pos);
    const hp_before_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = far_pos } });
    c.runSim(g, 1.5);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < hp_before_r);
}
