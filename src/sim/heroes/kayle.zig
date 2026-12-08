//! Kayle (The Righteous) — clean-room hero kit from docs/wiki/kayle.md.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

pub const def: c.data.HeroDef = .{
    .name = "凯尔",
    .title = "正义天使",
    .role = "混伤 · 成长核心",
    .lore = "圣焰随境界而盛，初试锋芒近身搏杀，终至超然御空裁决。",
    .passive = .{ "神圣崛起", "1/6/11/16 级依次进化：叠攻速加速、转远程 525 射程、炽焰波、625 射程且常驻满热忱" },
    .base = .{
        .hp = 670,
        .mp = 330,
        .hp_regen = 1.0,
        .mp_regen = 1.6,
        .ad = 50,
        .armor = 26,
        .mr = 22,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 175,
    },
    .per = .{
        .hp = 92,
        .mp = 50,
        .hp_regen = 0.10,
        .mp_regen = 0.16,
        .ad = 2.5,
        .armor = 4.2,
        .mr = 1.3,
        .as_pct = 0.015,
    },
    .projectile_speed = 0,
    .visual_base = .glint,
    .resource = .mana,
    .abilities = .{
        .{
            .name = "辐射爆炸",
            .desc = "0.25 秒后射出天体之剑，命中扩展造成魔伤、减速 25–45% (2 秒)并削减 15% 双抗 (4 秒)",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 12,
            .cd_per = 1,
            .mana = 60,
            .dmg = 60,
            .dmg_per = 30,
            .ap = 0.50,
            .dtype = .magic,
            .range = 900,
            .radius = 75,
            .speed = 1600,
            .explode = 160,
            .windup = 0.25,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.25,
            .cc_dur = 2.0,
        },
        .{
            .name = "天赐祝福",
            .desc = "治疗自身与目标（或范围内最低血量）友军 55–155 (+25% 法强) 并提供 2 秒移速（施法可移动）",
            .kind = .special,
            .style = .buff_haste,
            .cd = 15,
            .cd_per = 0,
            .mana = 70,
            .range = 900,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "星火之刃",
            .desc = "被动普攻附魔伤；主动强化下次普攻（6 级前变 525 远程），附 8–10% 已损生命魔伤，11 级后爆裂周围",
            .kind = .special,
            .style = .arc_slash,
            .cd = 8,
            .cd_per = 0.5,
            .mana = 0,
            .dtype = .magic,
            .radius = 350,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "神圣审判",
            .desc = "使一名友方英雄无敌 2.5 秒，结束后圣火降临对周围敌人造成 200–400 (+100% 额外攻击 +70% 法强) 魔伤",
            .kind = .special,
            .style = .ult_burst,
            .cd = 160,
            .cd_per = 40,
            .mana = 100,
            .dmg = 200,
            .dmg_per = 100,
            .ap = 0.70,
            .dtype = .magic,
            .range = 900,
            .radius = 525,
            .windup = 0,
            .recover = 0,
        },
    },
    .skill_order = .{ 2, 0, 1 },
    .build = &.{ .dorans_ring, .boots, .berserkers, .riftmaker, .rabadons, .void_staff, .zhonyas, .liandrys },
};

const q_range: f32 = 900;
const q_width: f32 = 75;
const q_speed: f32 = 1600;
const q_shred_dur: f32 = 4.0;
const q_slow_dur: f32 = 2.0;
const w_range: f32 = 900;
const w_ms_dur: f32 = 2.0;
const e_buff_dur: f32 = 6.0;
const e_splash_radius: f32 = 350;
const r_range: f32 = 900;
const r_radius: f32 = 525;
const r_dur: f32 = 2.5;
const ranged_proj_speed: f32 = 2200;
const flame_wave_speed: f32 = 1800;
const flame_wave_width: f32 = 100;
const base_hero_radius: f32 = 65.0;

// DynState layout:
// stacks: Zeal stacks (0..5, 5s)
// u[0]: E active buff ready (0/1)
// u[1]: E rank snapshot (1..5)
// u[2]: Q rank snapshot (1..5)
// u[3]: R rank snapshot (1..3)
// u[4]: R explosion guard (1 while R AoE circleHit runs)
// u[5]: E pending basic-attack impact variant (0 = none, 1 = pre-11 bolt, 2 = 11+ AoE splash)
// u[6]: R final-buildup light-pillar flag (1 in last 0.62s of self-R)
// u[7]: Q windup telegraph emitted guard (0/1)
// f[0]: E active remaining time
// f[1]: Q projectile active window
// f[2]: R invulnerability remaining time
// f[3]: E pending AoE splash damage snapshot
// ent[0]: R protected ally hero

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base_ad = def.base.ad + def.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn zealStacks(h: *const c.comp.Hero) u8 {
    if (h.level >= 16) return 5;
    return c.dynConst(h).stacks.count;
}

fn isExalted(h: *const c.comp.Hero) bool {
    return zealStacks(h) >= 5;
}

fn ePassiveDmg(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    if (h.rank[2] == 0) return 0;
    return 15.0 + 5.0 * @as(f32, @floatFromInt(h.rank[2] -| 1)) + 0.10 * bonusAd(h, st) + 0.20 * st.ap;
}

fn eExecDmg(g: *const Game, rank: u8, st: c.data.Stats, target: Entity) f32 {
    const thp = g.w.get(target, .health) orelse return 0;
    const missing = @max(0.0, thp.max - thp.hp);
    const pct = 0.08 + 0.005 * @as(f32, @floatFromInt(rank -| 1)) + 0.01 * (st.ap / 100.0);
    var dmg = missing * pct;
    if (g.w.get(target, .unit)) |tu| if (tu.kind.wild()) {
        dmg = @min(dmg, 400.0);
    };
    return dmg;
}

fn findWAlly(g: *Game, e: Entity, cursor: Vec2) Entity {
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);

    var cursor_pick: Entity = .none;
    var cursor_dist: f32 = 250.0;
    var lowest_pick: Entity = .none;
    var lowest_hp: f32 = std.math.floatMax(f32);

    for (g.heroes[my_team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        if (c.kits.realmIsolated(g, e, ally)) continue;
        const ap = c.posOf(g, ally);
        if (ap.dist(my_pos) > w_range) continue;

        const cd = ap.dist(cursor);
        if (cd < cursor_dist) {
            cursor_dist = cd;
            cursor_pick = ally;
        }
        if (g.w.get(ally, .health)) |ahp| {
            if (ahp.hp < lowest_hp) {
                lowest_hp = ahp.hp;
                lowest_pick = ally;
            }
        }
    }
    return if (!cursor_pick.isNone()) cursor_pick else lowest_pick;
}

fn findRAlly(g: *Game, e: Entity, cursor: Vec2) Entity {
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    var best: Entity = e;
    var best_dist: f32 = 250.0;

    for (g.heroes[my_team]) |ally| {
        if (g.aliveUnit(ally) == null) continue;
        if (!ally.eql(e) and c.kits.realmIsolated(g, e, ally)) continue;
        const ap = c.posOf(g, ally);
        if (ap.dist(my_pos) > r_range) continue;
        const cd = ap.dist(cursor);
        if (cd < best_dist) {
            best_dist = cd;
            best = ally;
        }
    }
    return best;
}

fn clearAllyRShield(g: *Game, caster: Entity, ally: Entity) void {
    if (ally.isNone() or ally.eql(caster)) return;
    const b = g.w.get(ally, .buffs) orelse return;
    var removed = false;
    for (&b.list) |*x| {
        if (x.kind == .shield and x.src.eql(caster) and x.value > 50000.0) {
            x.* = .{};
            removed = true;
        }
    }
    if (!removed) return;
    b.settle();
    if (g.w.get(ally, .health)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}

fn finishR(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const target_ally = d.ent[0];
    const rank = d.u[3];
    d.f[2] = 0;
    d.u[6] = 0;
    d.ent[0] = .none;

    g.fields.clearSlot(g, e, 3);
    clearAllyRShield(g, e, target_ally);

    const center = if (!target_ally.isNone() and g.aliveUnit(target_ally) != null)
        c.posOf(g, target_ally)
    else
        c.posOf(g, e);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    const r_dmg = 200.0 + 100.0 * @as(f32, @floatFromInt(rank -| 1)) + bonusAd(h, st) + 0.70 * st.ap;

    d.u[4] = 1;
    _ = c.circleHit(g, e, center, r_radius, &def.abilities[3], r_dmg, .none, 0, 0, .{});
    d.u[4] = 0;
    g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = r_radius, .a = &def.abilities[3], .src = e } });
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);

    if (h.cast.slot == 0) {
        if (d.u[7] == 0) {
            d.u[7] = 1;
            const my_pos = c.posOf(g, e);
            const q_dir = c.dirTo(my_pos, h.cast.at);
            g.fx(my_pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = q_range,
                .width = q_width,
                .dir = q_dir.angle(),
                .to = my_pos.add(q_dir.mul(q_range)),
                .team = c.teamOf(g, e),
                .color = def.abilities[0].color,
            });
        }
    } else {
        d.u[7] = 0;
    }

    if (h.level >= 16) {
        d.stacks.count = 5;
        d.stacks.timer = 5.0;
    } else {
        d.stacks.tick(c.dt);
    }

    if (d.u[0] == 1) {
        d.f[0] -= c.dt;
        if (d.f[0] <= 0) {
            d.u[0] = 0;
            d.f[0] = 0;
        }
    }

    if (d.f[1] > 0) {
        d.f[1] = @max(0.0, d.f[1] - c.dt);
    }

    if (g.w.get(e, .attack)) |at| {
        at.proj_speed = if (h.level >= 6 or d.u[0] == 1) ranged_proj_speed else 0.0;
    }
    if (g.w.get(e, .unit)) |u| {
        u.radius = if (h.level >= 11) base_hero_radius * 1.10 else base_hero_radius;
    }

    if (d.f[2] > 0) {
        d.f[2] -= c.dt;
        d.u[6] = if (d.f[2] > 0 and d.f[2] <= 0.62 and d.ent[0].eql(e)) 1 else 0;
        if (d.f[2] <= 0) finishR(g, e, h);
    } else {
        d.u[6] = 0;
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const stacks = zealStacks(h);
    if (stacks > 0) s.as_pct += 0.06 * @as(f32, @floatFromInt(stacks));
    if (stacks >= 5) s.ms *= 1.10;
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    if (h.level >= 16) return 450.0;
    if (h.level >= 6) return 350.0;
    if (c.dynConst(h).u[0] == 1) return 350.0;
    return 0.0;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 60.0 + 10.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)),
        1 => 70.0 + 5.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)),
        2 => 0.0,
        3 => 100.0,
        else => 0.0,
    };
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const c.comp.Hero) bool {
    return c.dynConst(h).u[0] == 1;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    var magic = ePassiveDmg(h, st);
    if (d.u[0] == 1) {
        magic += eExecDmg(g, d.u[1], st, target);
        return .{
            .magic_bonus = magic,
            .hit_style = .arc_slash,
            .vfx_slot = 2,
            .vfx_variant = if (h.level >= 11) @as(u8, 2) else @as(u8, 1),
        };
    }
    return .{
        .magic_bonus = magic,
        .vfx_slot = if (h.level >= 6) @as(u8, 2) else @as(u8, 255),
        .vfx_variant = 0,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};

    _ = d.stacks.add(5, 5.0);
    if (h.level >= 16) {
        d.stacks.count = 5;
        d.stacks.timer = 5.0;
    }

    if (h.level >= 11 and isExalted(h)) {
        const lv = std.math.clamp(h.level, 11, 18);
        const base_wave = 20.0 + 27.0 * @as(f32, @floatFromInt(lv - 11)) / 7.0;
        var wave_dmg = base_wave + 0.10 * bonusAd(h, st) + 0.25 * st.ap;
        if (st.crit > 0 and g.prng.random().float(f32) < st.crit) {
            wave_dmg *= 1.75 + st.crit_dmg;
        }
        const my_p = c.posOf(g, e);
        const dir = c.dirTo(my_p, c.posOf(g, target));
        _ = c.projectile.spawnLinear(g, .{
            .src = e,
            .team = c.teamOf(g, e),
            .start = my_p,
            .dir = dir,
            .speed = flame_wave_speed,
            .range = st.range + extraRange(h) + 120.0,
            .width = flame_wave_width,
            .dmg = wave_dmg,
            .dtype = .magic,
            .flags = .{ .ability = true, .proc = true },
            .pierce = true,
            .ability = &def.abilities[2],
            .vfx_slot = 2,
            .vfx_variant = 3,
            .color = def.color,
            .size = 32.0,
        });
    }

    if (d.u[0] == 1) {
        var splash = ePassiveDmg(h, st) + eExecDmg(g, d.u[1], st, target);
        if (h.level >= 11 and splash > 0 and st.crit > 0 and g.prng.random().float(f32) < st.crit) {
            splash *= 1.75 + st.crit_dmg;
        }
        d.f[3] = if (h.level >= 11) splash else 0;
        d.u[5] = if (h.level >= 11) 2 else 1;
        d.u[0] = 0;
        d.f[0] = 0;
    }
}

pub fn blocksDamage(_: *const Game, dst: Entity, h: *const c.comp.Hero, _: Entity) bool {
    const d = c.dynConst(h);
    return d.f[2] > 0 and d.ent[0].eql(dst);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, _: f32, flags: c.comp.DamageFlags) void {
    const d = c.dyn(h);
    if (flags.basic and !flags.proc and d.u[5] > 0) {
        const ev = d.u[5];
        const splash = d.f[3];
        d.u[5] = 0;
        d.f[3] = 0;
        const dst_pos = c.posOf(g, dst);
        const hit_dir = c.dirTo(c.posOf(g, src), dst_pos).angle();
        if (ev >= 2 and splash > 0 and !tu.kind.structure()) {
            _ = c.circleHit(g, src, dst_pos, e_splash_radius, &def.abilities[2], splash, .none, 0, 0, .{ .exclude = dst });
        }
        g.emit(.{ .area = .{
            .p = dst_pos,
            .dir = hit_dir,
            .radius = if (ev >= 2) e_splash_radius else 120.0,
            .a = &def.abilities[2],
            .src = src,
            .variant = ev,
        } });
    }
    if (tu.kind.structure() or !flags.ability or flags.proc) return;
    if (d.u[4] != 0 or d.f[1] <= 0) return;

    const slow_amt = 0.25 + 0.05 * @as(f32, @floatFromInt(d.u[2] -| 1));
    _ = c.effect.applyCc(g, src, dst, .slow, q_slow_dur, slow_amt);

    const b = g.w.get(dst, .buffs) orelse return;
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and (x.stats.armor < 0 or x.stats.mr < 0)) {
            x.time = q_shred_dur;
            return;
        }
    }
    if (g.w.get(dst, .stats)) |ds| {
        b.add(.{
            .kind = .stats,
            .stats = .{ .armor = -ds.armor * 0.15, .mr = -ds.mr * 0.15 },
            .time = q_shred_dur,
            .src = src,
        });
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[2] > 0) {
        clearAllyRShield(g, e, d.ent[0]);
        g.fields.clearSlot(g, e, 3);
    }
    d.u[5] = 0;
    d.u[6] = 0;
    d.u[7] = 0;
    d.f[3] = 0;
    if (g.w.get(e, .unit)) |u| u.radius = base_hero_radius;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const rank = ctx.spell.rank;
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);

    switch (ctx.spell.origin_slot) {
        0 => {
            const q_dmg = 60.0 + 30.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.60 * bonusAd(h, ctx.stats) + 0.50 * ctx.stats.ap;
            d.u[2] = rank;
            d.f[1] = 1.0;
            _ = c.fireBolt(g, e, ctx.cursor, ctx.spell.def, q_dmg, q_speed, q_range, q_width, false);
        },
        1 => {
            const heal_amt = 55.0 + 25.0 * @as(f32, @floatFromInt(rank -| 1)) + 0.25 * ctx.stats.ap;
            const ms_pct = 0.24 + 0.04 * @as(f32, @floatFromInt(rank -| 1)) + 0.08 * (ctx.stats.ap / 100.0);

            _ = c.effect.healUnit(g, e, e, heal_amt);
            if (g.w.get(e, .buffs)) |sb| sb.add(.{ .kind = .ms, .value = ms_pct, .time = w_ms_dur, .src = e });
            g.emit(.{ .area = .{ .p = my_pos, .dir = 0, .radius = 120.0, .a = &def.abilities[1], .src = e } });

            const ally = findWAlly(g, e, ctx.cursor);
            if (!ally.isNone()) {
                _ = c.effect.healUnit(g, e, ally, heal_amt);
                if (g.w.get(ally, .buffs)) |ab| ab.add(.{ .kind = .ms, .value = ms_pct, .time = w_ms_dur, .src = e });
                const ally_pos = c.posOf(g, ally);
                g.fields.clearSlot(g, e, 1);
                if (g.fields.spawnTether(e, ally, my_team, my_pos, w_range + 250.0, 0.28, 0, .magic)) |tidx| {
                    g.fields.list[tidx].slot = 1;
                    g.fields.list[tidx].resolve_pull = false;
                    g.fields.list[tidx].follow_owner = true;
                }
                g.emit(.{ .area = .{ .p = ally_pos, .dir = c.dirTo(my_pos, ally_pos).angle(), .radius = 120.0, .a = &def.abilities[1], .src = e } });
            }
        },
        2 => {
            d.u[0] = 1;
            d.u[1] = rank;
            d.f[0] = e_buff_dur;
            if (g.w.get(e, .attack)) |at| {
                at.proj_speed = ranged_proj_speed;
                at.cd = 0;
                at.windup = 0;
            }
        },
        3 => {
            const ally = findRAlly(g, e, ctx.cursor);
            if (!d.ent[0].isNone()) clearAllyRShield(g, e, d.ent[0]);
            d.ent[0] = ally;
            d.f[2] = r_dur;
            d.u[3] = rank;
            d.u[6] = 0;
            if (!ally.eql(e)) {
                c.effect.shieldUnit(g, ally, 999999.0, r_dur);
                if (g.w.get(ally, .buffs)) |ab| {
                    for (&ab.list) |*x| {
                        if (x.kind == .shield and x.value > 50000.0 and x.src.isNone()) {
                            x.src = e;
                            break;
                        }
                    }
                }
            }
            const ally_pos = c.posOf(g, ally);
            g.fields.clearSlot(g, e, 3);
            g.fx(ally_pos, .{
                .kind = .telegraph_ring,
                .dur = r_dur,
                .radius = r_radius,
                .team = my_team,
                .color = ctx.spell.def.color,
            });
            if (g.fields.spawnGroundZone(e, my_team, ally_pos, r_radius, r_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].slot = 3;
                g.fields.list[idx].follow_target = true;
                g.fields.list[idx].target = ally;
            }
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
    _ = ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= q_range * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.2)) } });
            return true;
        },
        1 => if (my_hp.hp < my_hp.max * 0.75 or (dist > st.range + extraRange(h) and dist < 750.0 and my_hp.hp < my_hp.max * 0.90)) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        },
        2 => if (dist <= @max(st.range + extraRange(h), 525.0) + 50.0) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        3 => if (dist <= r_radius and my_hp.hp < my_hp.max * 0.40) {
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

test "kayle P ascends range at 6/16, permanent Zeal at 16, and fires waves at 11+" {
    const g = try c.testDuel(.kayle);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    prepEnemyDummy(g, foe);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    // Level 18 duel has Transcendent (+450 range = 625 total) and permanent 5 Zeal stacks.
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6980, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    try std.testing.expectEqual(@as(f32, 450.0), extraRange(h));
    try std.testing.expectEqual(@as(u8, 5), zealStacks(h));
    try std.testing.expect(g.w.get(p, .attack).?.proj_speed > 0);
    try std.testing.expect(g.w.get(p, .unit).?.radius > base_hero_radius);

    // Attack foe at 580u; Aflame wave also hits a second target behind foe.
    const behind = g.heroes[1][1];
    prepEnemyDummy(g, behind);
    g.teleport(behind, .{ .x = 7060, .y = 7000 });
    g.tick();
    const behind_hp0 = g.w.get(behind, .health).?.hp;

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.8);
    g.command(p, .stop);

    try std.testing.expect(g.w.get(behind, .health).?.hp < behind_hp0);
}

test "kayle Q deals magic damage, slows, and shreds 15% armor and MR" {
    const g = try c.testDuel(.kayle);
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
    const foe_ar0 = g.w.get(foe, .stats).?.armor;
    const foe_mr0 = g.w.get(foe, .stats).?.mr;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6900, .y = 7000 } } });
    c.runSim(g, 0.08);
    var saw_q_tele = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_rect and fx.radius == q_range and fx.width == q_width) saw_q_tele = true;
    }
    try std.testing.expect(saw_q_tele);
    c.runSim(g, 0.57);

    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0 - 80);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(g.w.get(foe, .stats).?.armor < foe_ar0 * 0.90);
    try std.testing.expect(g.w.get(foe, .stats).?.mr < foe_mr0 * 0.90);
}

test "kayle W heals and hastes self plus lowest-HP ally in range" {
    const g = try c.testDuel(.kayle);
    defer g.destroy();

    const p = g.player;
    const ally = g.heroes[0][1];
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(ally, .{ .x = 6700, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const p_hp = g.w.get(p, .health).?;
    const a_hp = g.w.get(ally, .health).?;
    p_hp.hp = p_hp.max * 0.5;
    a_hp.hp = a_hp.max * 0.4;
    const p_before = p_hp.hp;
    const a_before = a_hp.hp;
    const a_ms0 = g.w.get(ally, .stats).?.ms;

    // Self-cast automatically picks injured ally in 900 range.
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.1);

    try std.testing.expect(p_hp.hp > p_before + 100);
    try std.testing.expect(a_hp.hp > a_before + 100);
    try std.testing.expect(g.w.get(ally, .stats).?.ms > a_ms0 + 50);

    var saw_w_tether = false;
    for (g.fields.list) |f| {
        if (f.kind == .tether and f.slot == 1 and f.owner.eql(p) and f.target.eql(ally) and !f.resolve_pull) saw_w_tether = true;
    }
    try std.testing.expect(saw_w_tether);
}

test "kayle E adds missing-HP execute magic damage and Aflame AoE splash" {
    const g = try c.testDuel(.kayle);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const extra = g.heroes[1][1];
    prepEnemyDummy(g, foe);
    prepEnemyDummy(g, extra);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6850, .y = 7000 });
    g.teleport(extra, .{ .x = 6850, .y = 7200 });
    g.tick();
    c.runSim(g, 0.05);

    const foe_hp = g.w.get(foe, .health).?;
    foe_hp.hp = foe_hp.max * 0.30;
    const foe_before = foe_hp.hp;
    const extra_before = g.w.get(extra, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.05);
    const mod_e = modifyBasicAttack(g, p, g.w.get(p, .hero).?, foe);
    try std.testing.expectEqual(@as(u8, 2), mod_e.vfx_slot);
    try std.testing.expectEqual(@as(u8, 2), mod_e.vfx_variant);

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.7);
    g.command(p, .stop);
    c.runSim(g, 0.05);

    try std.testing.expect(foe_hp.hp < foe_before - 120);
    try std.testing.expect(g.w.get(extra, .health).?.hp < extra_before);
    try std.testing.expectEqual(@as(u8, 0), g.w.get(p, .hero).?.kit.dyn.u[0]);
}

test "kayle R grants 2.5s invulnerability then deals AoE magic damage" {
    const g = try c.testDuel(.kayle);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    prepEnemyDummy(g, foe);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;

    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const p_hp0 = g.w.get(p, .health).?.hp;
    const foe_hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6400, .y = 7000 } } });
    g.command(foe, .{ .attack = p });
    c.runSim(g, 0.1);

    var saw_r_tele = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_ring and fx.radius == r_radius) saw_r_tele = true;
    }
    try std.testing.expect(saw_r_tele);

    var saw_r_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 3 and f.owner.eql(p) and f.follow_target) saw_r_field = true;
    }
    try std.testing.expect(saw_r_field);

    c.runSim(g, 1.9);
    g.command(foe, .stop);

    // Invulnerable for 2.5s: Kayle takes zero damage from enemy attacks.
    try std.testing.expect(g.w.get(p, .health).?.hp >= p_hp0 - 1);

    // Finish the 2.5s duration so holy fire strikes enemies in 525 radius.
    c.runSim(g, 0.65);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0 - 150);
}
