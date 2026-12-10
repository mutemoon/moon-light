//! 阿狸 — 九尾妖狐（爆发法师）：灵魂掠夺续航、双段欺诈宝珠、狐火寻敌、魅惑增伤、灵魄三段突进。
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const passive_stack_cap: u16 = 9;
const q_ms_boost: f32 = 0.25;
const q_ms_dur: f32 = 1.5;
const w_ms_boost: f32 = 0.40;
const w_ms_dur: f32 = 2.0;
const w_orbit_ttl: f32 = 2.5;
const w_orbit_arm: f32 = 0.25;
const w_orbit_radius: f32 = 105.0;
const w_orbit_speed: f32 = 4.5;
const w_acquire_range: f32 = 725.0;
const w_fly_speed: f32 = 1400.0;
const e_amp_dur: f32 = 3.0;
const e_amp_frac: f32 = 0.20;
const r_recast_window: f32 = 15.0;
const r_inter_dash_cd: f32 = 0.40;
const r_dash_speed: f32 = 1500.0;
const r_bolt_speed: f32 = 1600.0;
const r_bolt_max_targets: usize = 3;
const w_stagger_dt: f32 = 0.16;

const q_return_ability: data.Ability = blk: {
    var ret = def.abilities[0];
    ret.dtype = .true_damage;
    break :blk ret;
};

pub const def: data.HeroDef = .{
    .name = "阿狸",
    .title = "九尾妖狐",
    .role = "法师",
    .lore = "游走于月林幽雾间的九尾灵狐，以妖火与魂魄摄人心神，在灵动穿梭中取敌性命。",
    .passive = .{
        "灵魂掠夺",
        "击杀非建筑单位或技能命中敌人时积攒灵魂碎片，满9层自动消耗并治疗自身；参与击杀英雄触发强效灵魂治疗。",
    },
    .base = .{
        .hp = 590,
        .mp = 418,
        .hp_regen = 2.5,
        .mp_regen = 8.0,
        .ad = 53,
        .armor = 21,
        .mr = 30,
        .attack_speed = 0.668,
        .ms = 330,
        .range = 550,
    },
    .per = .{
        .hp = 96,
        .mp = 25,
        .hp_regen = 0.6,
        .mp_regen = 0.8,
        .ad = 3.0,
        .armor = 4.7,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1750,
    .visual_base = .irelia,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .sorc_shoes, .liandrys, .rabadons, .zhonyas, .void_staff },
    .abilities = .{
        .{
            .name = "欺诈宝珠",
            .desc = "沿直线掷出宝珠造成魔法伤害，到达终点后折返造成真实伤害，并获得衰减移速加成。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 7,
            .mana = 55,
            .dmg = 35,
            .dmg_per = 25,
            .ap = 0.50,
            .dtype = .magic,
            .range = 900,
            .radius = 100,
            .speed = 1550,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "狐火",
            .desc = "获得2秒衰减40%移速并召唤三团环绕妖火，自动追踪附近敌人（优先魅惑目标与英雄）。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 9,
            .cd_per = 1,
            .mana = 30,
            .dmg = 40,
            .dmg_per = 20,
            .ap = 0.40,
            .dtype = .magic,
            .range = 550,
            .radius = 550,
            .windup = 0.05,
            .recover = 0.05,
        },
        .{
            .name = "魅惑",
            .desc = "献出飞吻对命中的首个敌人造成魔法伤害并魅惑1.2–2.0秒，同时标记其承受自身额外20%伤害。",
            .kind = .special,
            .style = .ult_control,
            .cd = 12,
            .mana = 60,
            .dmg = 80,
            .dmg_per = 40,
            .ap = 0.85,
            .dtype = .magic,
            .range = 1000,
            .radius = 60,
            .speed = 1550,
            .cc = .charm,
            .cc_dur = 1.2,
            .cc_amt = 0.65,
            .windup = 0.25,
            .recover = 0.05,
        },
        .{
            .name = "灵魄冲击",
            .desc = "向目标方向灵动突进并向至多3名可见敌人发射魂魄弹，15秒内可重施2次；参与击杀可延长窗口并补回1次充能。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 140,
            .cd_per = 20,
            .mana = 100,
            .dmg = 75,
            .dmg_per = 50,
            .ap = 0.35,
            .dtype = .magic,
            .range = 500,
            .radius = 600,
            .speed = 1500,
            .windup = 0.05,
            .recover = 0.05,
        },
    },
};

pub fn manaCost(h: *const comp.Hero, slot: u8) f32 {
    const sp = c.spellbook.resolveSlot(h, slot);
    if (sp.free_mana) return 0;
    if (sp.origin_slot == 0) return 55.0 + 10.0 * @as(f32, @floatFromInt(sp.rank -| 1));
    return sp.def.mana;
}

pub fn canCastDuringDash(_: *const comp.Hero, slot: u8) bool {
    return slot == 1;
}

pub fn canCast(_: *Game, _: Entity, h: *const comp.Hero, slot: u8, _: ?Vec2) bool {
    if (slot == 3 and c.dynConst(h).recast.active()) return false;
    return true;
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[2] > 0) {
        d.f[2] -= c.dt;
        if (d.f[2] <= 0) {
            d.f[2] = 0;
            d.ent[0] = .none;
        }
    }

    // Emit crisp linear skillshot telegraph during Q/E cast windup.
    if (h.cast.slot == 0 or h.cast.slot == 2) {
        if (d.u[3] == 0 and h.cast.t > 0) {
            d.u[3] = 1;
            const ab = &data.hero(h.kind).abilities[h.cast.slot];
            const pos = c.posOf(g, e);
            const dir = c.dirTo(pos, h.cast.at);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = ab.range,
                .width = ab.radius,
                .dir = dir.angle(),
                .to = pos.add(dir.mul(ab.range)),
                .team = c.teamOf(g, e),
                .color = ab.color,
            });
        }
    } else {
        d.u[3] = 0;
    }

    // Q turnaround + W delayed homing lock-on (so fox-fires visibly orbit before streaking out).
    const q_name = def.abilities[0].name;
    const w_name = def.abilities[1].name;
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    var pq = g.w.query(&.{ .proj, .pos });
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (!p.src.eql(e)) continue;
        const ab = p.ability orelse continue;
        if (p.mode == .boomerang_back and ab.dtype == .magic and c.std.mem.eql(u8, ab.name, q_name)) {
            p.ability = &q_return_ability;
            g.emit(.{ .area = .{
                .p = pr.get(.pos).p,
                .dir = p.dir.angle(),
                .radius = ab.radius,
                .a = ab,
                .src = e,
            } });
        } else if (p.mode == .orbit and p.orbit_ttl <= w_orbit_ttl - w_orbit_arm and c.std.mem.eql(u8, ab.name, w_name)) {
            const tgt = findFoxFireTarget(g, e, my_team, my_pos, w_acquire_range);
            if (!tgt.isNone()) {
                p.target = tgt;
                p.mode = .homing;
            }
        }
    }

    // W staggered Fox-Fire launches so orbs visibly orbit before streaking out.
    if (d.u[1] > 0) {
        d.f[3] -= c.dt;
        if (d.f[3] <= 0) {
            const idx: usize = 3 - d.u[1];
            const angle = @as(f32, @floatFromInt(idx)) * (2.0 * c.std.math.pi / 3.0);
            const w_def = &data.hero(.ahri).abilities[1];
            _ = c.projectile.spawnOrbit(g, .{
                .src = e,
                .team = c.teamOf(g, e),
                .angle = angle,
                .radius = w_orbit_radius,
                .orbit_speed = w_orbit_speed,
                .ttl = w_orbit_ttl,
                .fly_speed = w_fly_speed,
                .dmg = d.f[4],
                .dtype = .magic,
                .flags = .{ .ability = true },
                .ability = w_def,
                .color = w_def.color,
                .size = 24,
            });
            d.u[1] -= 1;
            d.f[3] = if (d.u[1] > 0) w_stagger_dt else 0;
        }
    }

    // R spirit bolts fire at dash landing (or immediately if dash was zero-length).
    if (d.u[4] != 0) {
        const m = g.w.get(e, .mover);
        if (m == null or m.?.dash_t <= 0) {
            d.u[4] = 0;
            fireSpiritBolts(g, e, &data.hero(.ahri).abilities[3], d.f[5]);
        }
    }

    if (d.recast.tick(c.dt)) |cd| {
        h.cd[3] = cd;
        h.cd_max[3] = cd;
    }
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (slot != 3) return false;
    const d = c.dyn(h);
    if (!d.recast.active() or h.cd[3] > 0) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    if (c.effect.blocksCast(b) or c.effect.blocksDash(b)) return false;

    const sp = c.spellbook.resolveSlot(h, 3);
    const st = g.w.get(e, .stats).?.*;
    const dmg = c.spellbook.computeDamage(sp, st);
    const saved_cd = if (d.recast.full_cd > 0) d.recast.full_cd else sp.def.cooldown(sp.rank, st);
    const pos = c.posOf(g, e);
    const face = c.dirTo(pos, cursor).angle();
    if (g.w.get(e, .pos)) |pcomp| pcomp.face = face;
    g.emit(.{ .cast = .{ .src = e, .slot = 3, .p = pos, .dir = face, .a = sp.def } });
    g.emit(.{ .release = .{ .src = e, .slot = 3, .p = pos, .dir = face, .a = sp.def } });

    performSpiritDash(g, e, h, sp.def, dmg, cursor);
    _ = d.recast.advance(r_recast_window);
    if (d.recast.active()) {
        h.cd[3] = r_inter_dash_cd;
        h.cd_max[3] = saved_cd;
    } else {
        h.cd[3] = saved_cd;
        h.cd_max[3] = saved_cd;
    }
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return;
    const b = g.w.get(e, .buffs) orelse return;
    const d = c.dyn(h);

    switch (ctx.spell.origin_slot) {
        0 => {
            const dir = c.dirTo(pos, ctx.cursor);
            _ = c.projectile.spawnBoomerang(g, .{
                .src = e,
                .team = u.team,
                .start = pos.add(dir.mul(u.radius)),
                .dir = dir,
                .speed = a.speed,
                .range = a.range,
                .width = a.radius,
                .dmg = ctx.dmg,
                .return_dmg = ctx.dmg,
                .dtype = .magic,
                .return_dtype = .true_damage,
                .pierce = true,
                .ability = a,
                .color = a.color,
                .size = 44,
            });
            b.add(.{ .kind = .ms, .value = q_ms_boost, .time = q_ms_dur, .dur = q_ms_dur });
        },
        1 => {
            // Flush any lingering staggered flames before refreshing W.
            while (d.u[1] > 0) : (d.u[1] -= 1) {
                const idx: usize = 3 - d.u[1];
                const angle = @as(f32, @floatFromInt(idx)) * (2.0 * c.std.math.pi / 3.0);
                _ = c.projectile.spawnOrbit(g, .{
                    .src = e,
                    .team = u.team,
                    .angle = angle,
                    .radius = w_orbit_radius,
                    .orbit_speed = w_orbit_speed,
                    .ttl = w_orbit_ttl,
                    .fly_speed = w_fly_speed,
                    .dmg = d.f[4],
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .ability = a,
                    .color = a.color,
                    .size = 24,
                });
            }
            b.add(.{ .kind = .ms, .value = w_ms_boost, .time = w_ms_dur, .dur = w_ms_dur });
            // Prioritise charmed target for primary flame; stagger remaining flames in orbit.
            const charmed = findCharmedEnemy(g, e, u.team, pos, a.range);
            if (!charmed.isNone()) {
                const start = pos.add(Vec2.fromAngle(0).mul(w_orbit_radius));
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = u.team,
                    .start = start,
                    .target = charmed,
                    .speed = w_fly_speed,
                    .dmg = ctx.dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .ability = a,
                    .color = a.color,
                    .size = 24,
                });
            } else {
                _ = c.projectile.spawnOrbit(g, .{
                    .src = e,
                    .team = u.team,
                    .angle = 0,
                    .radius = w_orbit_radius,
                    .orbit_speed = w_orbit_speed,
                    .ttl = w_orbit_ttl,
                    .fly_speed = w_fly_speed,
                    .dmg = ctx.dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .ability = a,
                    .color = a.color,
                    .size = 24,
                });
            }
            d.u[1] = 2;
            d.f[3] = w_stagger_dt;
            d.f[4] = ctx.dmg * 0.40;
        },
        2 => {
            d.u[2] = ctx.spell.rank;
            _ = c.fireBolt(g, e, ctx.cursor, a, ctx.dmg, a.speed, a.range, a.radius, false);
        },
        3 => {
            const full_cd = a.cooldown(ctx.spell.rank, ctx.stats);
            performSpiritDash(g, e, h, a, ctx.dmg, ctx.cursor);
            d.recast.arm(full_cd, r_recast_window, 3);
            h.cd[3] = r_inter_dash_cd;
            h.cd_max[3] = full_cd;
        },
        else => {},
    }
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (!flags.ability or flags.proc or tu.kind.structure() or dealt <= 0) return;
    const d = c.dyn(h);

    // Essence Theft stack gain on ability hit; full 9 stacks heal immediately.
    gainEssenceStack(g, src, h, 1);

    // Apply Charm rank-scaled duration & damage-amp mark when Charm strikes.
    if (g.w.get(dst, .buffs)) |db| {
        for (&db.list) |*x| {
            if (x.kind == .charm and x.src.eql(src) and !d.ent[0].eql(dst)) {
                const charm_dur = 1.2 + 0.2 * @as(f32, @floatFromInt(d.u[2] -| 1));
                x.time = @max(x.time, charm_dur);
                _ = c.effect.applyCc(g, src, dst, .slow, charm_dur, 0.65);
                d.ent[0] = dst;
                d.f[2] = e_amp_dur;
                return;
            }
        }
    }

    // Bonus 20% magic damage against the charmed/marked target.
    if (d.f[2] > 0 and d.ent[0].eql(dst)) {
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = dealt * e_amp_frac,
            .dtype = .magic,
            .flags = .{ .proc = true },
        });
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, _: Entity, victim_kind: data.UnitKind) void {
    if (victim_kind.structure() or victim_kind == .hero) return;
    gainEssenceStack(g, killer, kh, 1);
}

pub fn onHeroTakedown(g: *Game, killer: Entity, _: Entity) void {
    const h = g.w.get(killer, .hero) orelse return;
    const st = g.w.get(killer, .stats) orelse return;
    const d = c.dyn(h);

    const heal_amt = c.effect.levelLerp(h.level, 75.0, 175.59) + 0.30 * st.ap;
    _ = c.effect.healUnit(g, killer, killer, heal_amt);

    if (d.recast.active()) {
        d.recast.timer = @min(r_recast_window, d.recast.timer + 10.0);
        if (d.recast.max_stages -| d.recast.stage < 3) {
            d.recast.max_stages += 1;
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const a = ctx.a;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const pred = tp.add(ctx.vel.mul(0.2));
    switch (ctx.slot) {
        2 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = pred } });
            return true;
        },
        0 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = pred } });
            return true;
        },
        1 => if (dist <= a.range) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        3 => {
            const d = c.dynConst(ctx.h);
            const my_hp = g.w.get(e, .health) orelse return false;
            const engage = d.recast.active() or ctx.ehp.hp < ctx.ehp.max * 0.85 or my_hp.hp < my_hp.max * 0.85;
            if (engage and dist <= a.range + 150) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

fn gainEssenceStack(g: *Game, e: Entity, h: *comp.Hero, count: u16) void {
    const d = c.dyn(h);
    d.perm_u += count;
    if (d.perm_u >= passive_stack_cap) {
        d.perm_u -= passive_stack_cap;
        const st = g.w.get(e, .stats) orelse return;
        const heal_amt = c.effect.levelLerp(h.level, 35.0, 102.06) + 0.20 * st.ap;
        _ = c.effect.healUnit(g, e, e, heal_amt);
    }
}

fn findFoxFireTarget(g: *Game, src: Entity, team: u8, center: Vec2, range: f32) Entity {
    const charmed = findCharmedEnemy(g, src, team, center, range);
    if (!charmed.isNone()) return charmed;
    var best_hero: Entity = .none;
    var hero_d: f32 = range;
    var best_unit: Entity = .none;
    var unit_d: f32 = range;
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        const dist = r.get(.pos).p.dist(center);
        if (dist > range) continue;
        if (tu.kind == .hero) {
            if (dist < hero_d) {
                hero_d = dist;
                best_hero = r.e;
            }
        } else if (dist < unit_d) {
            unit_d = dist;
            best_unit = r.e;
        }
    }
    return if (!best_hero.isNone()) best_hero else best_unit;
}

fn findCharmedEnemy(g: *Game, src: Entity, team: u8, center: Vec2, range: f32) Entity {
    var best: Entity = .none;
    var best_d: f32 = range;
    var q = g.w.query(&.{ .unit, .pos, .health, .buffs });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, src, r.e)) continue;
        if (!r.get(.buffs).has(.charm)) continue;
        const dist = r.get(.pos).p.dist(center);
        if (dist <= best_d) {
            best_d = dist;
            best = r.e;
        }
    }
    return best;
}

fn performSpiritDash(g: *Game, e: Entity, h: *comp.Hero, a: *const data.Ability, dmg: f32, cursor: Vec2) void {
    const d = c.dyn(h);
    _ = c.effect.dashUnit(g, e, .{
        .cursor = cursor,
        .range = a.range,
        .speed = r_dash_speed,
        .wall_mode = .cross_if_landable,
    });
    const m = g.w.get(e, .mover);
    if (m != null and m.?.dash_t > 0) {
        d.u[4] = 1;
        d.f[5] = dmg;
    } else {
        d.u[4] = 0;
        fireSpiritBolts(g, e, a, dmg);
    }
}

fn fireSpiritBolts(g: *Game, e: Entity, a: *const data.Ability, dmg: f32) void {
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |pcomp| pcomp.face else 0;
    g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 140, .a = a, .src = e } });

    var chosen: [r_bolt_max_targets]Entity = @splat(.none);
    var dists: [r_bolt_max_targets]f32 = @splat(c.std.math.floatMax(f32));
    var is_hero: [r_bolt_max_targets]bool = @splat(false);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const tu = r.get(.unit);
        if (tu.kind.structure() or !g.aimable(r.e, u.team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const dist = r.get(.pos).p.dist(pos);
        if (dist > a.radius + tu.radius) continue;
        const hero_flag = tu.kind == .hero;

        for (0..r_bolt_max_targets) |slot| {
            const better = chosen[slot].isNone() or
                (hero_flag and !is_hero[slot]) or
                (hero_flag == is_hero[slot] and dist < dists[slot]);
            if (better) {
                var j = r_bolt_max_targets - 1;
                while (j > slot) : (j -= 1) {
                    chosen[j] = chosen[j - 1];
                    dists[j] = dists[j - 1];
                    is_hero[j] = is_hero[j - 1];
                }
                chosen[slot] = r.e;
                dists[slot] = dist;
                is_hero[slot] = hero_flag;
                break;
            }
        }
    }

    for (chosen) |tgt| {
        if (tgt.isNone()) continue;
        _ = c.projectile.spawnHoming(g, .{
            .src = e,
            .team = u.team,
            .start = pos,
            .target = tgt,
            .speed = r_bolt_speed,
            .dmg = dmg,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .ability = a,
            .color = a.color,
            .size = 24,
        });
    }
}

test "ahri P Q W E R exercise" {
    const g = try c.testDuel(.ahri);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const h = g.w.get(p, .hero).?;
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const foe_pos: Vec2 = .{ .x = 6700, .y = 7000 };
    g.teleport(foe, foe_pos);
    g.tick();

    const foe_hp0 = g.w.get(foe, .health).?.hp;

    // E: Charm
    g.command(p, .{ .cast = .{ .slot = 2, .at = foe_pos } });
    c.runSim(g, 0.7);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try c.std.testing.expect(g.w.get(foe, .buffs).?.has(.charm));

    // Q: Orb of Deception (boomerang out magic + turnaround + return true damage + MS buff)
    const foe_hp1 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_pos } });
    c.runSim(g, 1.8);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp1);

    // W: Fox-Fire (staggered homing bolts + MS burst)
    const foe_hp2 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = foe_pos } });
    c.runSim(g, 0.8);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp2);

    // R: Spirit Rush + dash-landing bolts + recast + takedown extra charge
    const foe_hp3 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 0.7);
    try c.std.testing.expect(c.dynConst(h).recast.active());
    const foe_hp_r1 = g.w.get(foe, .health).?.hp;
    try c.std.testing.expect(foe_hp_r1 < foe_hp3);

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.6);
    try c.std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_r1);

    // P: Essence Theft healing via stacks and hero takedown
    const my_hp = g.w.get(p, .health).?;
    my_hp.hp = my_hp.max * 0.5;
    c.dyn(h).perm_u = 8;
    gainEssenceStack(g, p, h, 1);
    try c.std.testing.expect(my_hp.hp > my_hp.max * 0.5);

    const hp_before_td = my_hp.hp;
    onHeroTakedown(g, p, foe);
    try c.std.testing.expect(my_hp.hp > hp_before_td);
    try c.std.testing.expect(c.dynConst(h).recast.active());
}
