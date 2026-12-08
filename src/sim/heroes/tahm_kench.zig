//! Tahm Kench (塔姆) — The River King. Melee tank/support with Acquired Taste stacks, Tongue Lash, Abyssal Dive, Thick Skin grey health, and Devour.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const taste_max_stacks: u8 = 3;
const taste_dur: f32 = 5.0;

// DynState layout:
// f[0..3]: Acquired Taste remaining duration per tracked enemy
// f[4]: Thick Skin grey health stored
// f[5]: Thick Skin out-of-combat decay delay timer
// f[7]: Q Tongue Lash projectile active window
// f[8]: W/R direct ability hit guard window
// u[0..3]: Acquired Taste stack count (0..3) per tracked enemy
// u[3]: Devour visual carry state (0 = none, 1 = carrying ally, 2 = carrying enemy)
// u[4]: Devour target is enemy (1) or ally (0)
// u[5]: Devour cast rank (1..3)
// u[6]: W Abyssal Dive phase (0 = idle, 1 = diving in, 2 = submerged underground)
// u[7]: E Thick Skin shield active flag (1 = active, 0 = inactive)
// ent[0..3]: Acquired Taste tracked enemy entities
// ent[3]: Devour carried entity

const taste_slots: usize = 3;
const devour_ent_idx: usize = 3;
const grey_hp_idx: usize = 4;
const grey_delay_idx: usize = 5;
const q_flight_idx: usize = 7;
const wr_ignore_idx: usize = 8;
const devour_vis_u_idx: usize = 3;
const devour_enemy_u_idx: usize = 4;
const devour_rank_u_idx: usize = 5;
const w_phase_u_idx: usize = 6;
const e_shield_u_idx: usize = 7;

const q_width: f32 = 70.0;
const q_proj_speed: f32 = 2600.0;
const w_radius: f32 = 275.0;
const w_dive_dur: f32 = 1.25;
const w_submerge_at: f32 = 0.55;
const e_ally_check_range: f32 = 800.0;
const e_decay_delay: f32 = 4.0;
const e_shield_dur: f32 = 2.5;
const r_carry_dur: f32 = 3.0;
const r_ally_shield_dur: f32 = 5.5;
const r_enemy_stun_dur: f32 = 1.5;
const r_ally_carry_ms_val: f32 = 0.001;

pub const def: c.data.HeroDef = .{
    .name = "塔姆",
    .title = "河流之王",
    .role = "坦克 · 辅助",
    .lore = "潜行于水脉深处的贪婪巨兽，以厚重鳞甲吞噬伤害，并用巨舌与深渊潜行主宰战局。",
    .passive = .{ "品味", "普攻与舌头打击为敌人叠加最多3层持续5秒的品味，每次攻击附加随等级、法强和额外生命值提升的魔法伤害；满3层时可吞噬敌方英雄。" },
    .base = .{ .hp = 640, .mp = 325, .hp_regen = 6.5, .mp_regen = 8.0, .ad = 56, .armor = 39, .mr = 32, .attack_speed = 0.658, .ms = 335, .range = 175 },
    .per = .{ .hp = 103, .mp = 50, .hp_regen = 0.55, .mp_regen = 1.0, .ad = 3.2, .armor = 4.7, .mr = 2.05, .as_pct = 0.025 },
    .projectile_speed = 0,
    .visual_base = .warden,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_shield, .heartsteel, .steelcaps, .sunfire_aegis, .spirit_visage, .unending_despair, .jaksho },
    .abilities = .{
        .{
            .name = "舌头打击",
            .desc = "吐出长舌伤害并减速首个命中的敌人50%（2秒），叠加品味并命中英雄时回复自身已损失生命值。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 7,
            .cd_per = 0.5,
            .mana = 50,
            .dmg = 75,
            .dmg_per = 45,
            .ap = 1.0,
            .dtype = .magic,
            .range = 900,
            .radius = q_width,
            .windup = 0.25,
            .recover = 0.1,
            .cc = .slow,
            .cc_amt = 0.50,
            .cc_dur = 2.0,
        },
        .{
            .name = "深渊潜行",
            .desc = "短暂蓄力潜入地下并突现于目标地点，击飞周围敌人1秒并造成魔法伤害；命中英雄返还40%-50%冷却。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 21,
            .cd_per = 1,
            .mana = 60,
            .dmg = 100,
            .dmg_per = 35,
            .ap = 1.5,
            .dtype = .magic,
            .range = 1000,
            .radius = w_radius,
            .windup = 0.1,
            .recover = 0.1,
            .cc = .knockup,
            .cc_dur = 1.0,
        },
        .{
            .name = "厚皮",
            .desc = "被动：将所受伤害的15%-47%（附近有多名敌方英雄时为42%-50%）储存为灰色生命值并在脱战后回复。主动：将灰色生命值转化为护盾。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 3,
            .mana = 0,
            .shield_per = 1.0,
            .buff_dur = e_shield_dur,
        },
        .{
            .name = "吞噬",
            .desc = "吞噬一名友方英雄（提供护盾）或满3层品味的敌方英雄（最多3秒），再次施放将其吐出，对敌人造成魔法伤害并眩晕1.5秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dmg = 100,
            .dmg_per = 150,
            .dtype = .magic,
            .range = 250,
            .windup = 0.15,
            .recover = 0.1,
            .cc = .stun,
            .cc_dur = r_enemy_stun_dur,
        },
    },
};

fn bonusHp(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base_hp = def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.hp - base_hp);
}

fn passivePerStack(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    return c.effect.levelLerp(h.level, 6.0, 48.0) + 0.015 * st.ap + 0.045 * bonusHp(h, st);
}

fn getStacks(h: *const c.comp.Hero, target: Entity) u8 {
    if (target.isNone()) return 0;
    const d = c.dynConst(h);
    for (0..taste_slots) |i| {
        if (d.ent[i].eql(target) and d.f[i] > 0) return d.u[i];
    }
    return 0;
}

fn syncTasteBuff(g: *Game, src: Entity, target: Entity, stacks: u8) void {
    const bf = g.w.get(target, .buffs) orelse return;
    var found = false;
    for (&bf.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value >= 0.5 and x.value <= 3.5) {
            if (stacks == 0) {
                x.* = .{};
            } else if (!found) {
                x.value = @floatFromInt(stacks);
                x.time = taste_dur;
                x.dur = taste_dur;
                x.stats = .{};
                found = true;
            } else {
                x.* = .{};
            }
        }
    }
    if (stacks > 0 and !found) {
        bf.add(.{ .kind = .stats, .value = @floatFromInt(stacks), .time = taste_dur, .dur = taste_dur, .src = src });
    } else {
        bf.settle();
    }
}

fn addStack(g: *Game, src: Entity, h: *c.comp.Hero, target: Entity) u8 {
    if (target.isNone()) return 0;
    const d = c.dyn(h);
    var free_idx: ?usize = null;
    var oldest_idx: usize = 0;
    var oldest_t: f32 = std.math.floatMax(f32);

    for (0..taste_slots) |i| {
        if (d.ent[i].eql(target) and d.f[i] > 0) {
            d.u[i] = @min(taste_max_stacks, d.u[i] +| 1);
            d.f[i] = taste_dur;
            syncTasteBuff(g, src, target, d.u[i]);
            return d.u[i];
        }
        if ((d.ent[i].isNone() or d.f[i] <= 0) and free_idx == null) {
            free_idx = i;
        }
        if (d.f[i] < oldest_t) {
            oldest_t = d.f[i];
            oldest_idx = i;
        }
    }
    const idx = free_idx orelse oldest_idx;
    if (!d.ent[idx].isNone() and !d.ent[idx].eql(target) and d.f[idx] > 0) {
        syncTasteBuff(g, src, d.ent[idx], 0);
    }
    d.ent[idx] = target;
    d.u[idx] = 1;
    d.f[idx] = taste_dur;
    syncTasteBuff(g, src, target, 1);
    return 1;
}

fn clearStacks(g: *Game, src: Entity, h: *c.comp.Hero, target: Entity) void {
    const d = c.dyn(h);
    for (0..taste_slots) |i| {
        if (d.ent[i].eql(target)) {
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
        }
    }
    syncTasteBuff(g, src, target, 0);
}

fn findDevourTarget(g: *Game, e: Entity, h: *const c.comp.Hero, cursor: Vec2) Entity {
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    const max_r = def.abilities[3].range;

    var best: Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);

    var q = g.w.query(&.{ .hero, .unit, .pos, .health });
    while (q.next()) |r| {
        if (r.e.eql(e)) continue;
        const u = r.get(.unit);
        if (!u.alive or c.kits.realmIsolated(g, e, r.e)) continue;
        const dist = r.get(.pos).p.dist(my_pos) - u.radius;
        if (dist > max_r) continue;
        if (u.team != my_team) {
            if (!g.targetable(r.e, my_team)) continue;
            if (getStacks(h, r.e) < taste_max_stacks) continue;
        }
        const score = r.get(.pos).p.dist(cursor);
        if (score < best_score) {
            best_score = score;
            best = r.e;
        }
    }
    return best;
}

fn spitOut(g: *Game, e: Entity, h: *c.comp.Hero, cursor: Vec2) void {
    const d = c.dyn(h);
    const target = d.ent[devour_ent_idx];
    const is_enemy = d.u[devour_enemy_u_idx] != 0;
    const rank = @max(@as(u8, 1), d.u[devour_rank_u_idx]);
    d.ent[devour_ent_idx] = .none;
    d.u[devour_vis_u_idx] = 0;
    d.u[devour_enemy_u_idx] = 0;
    d.u[devour_rank_u_idx] = 0;

    if (target.isNone() or g.aliveUnit(target) == null) return;

    if (g.w.get(target, .buffs)) |tb| {
        tb.remove(.stasis);
        tb.remove(.suppress);
        if (!is_enemy) {
            for (&tb.list) |*x| {
                if (x.kind == .ms and x.src.eql(e) and @abs(x.value - r_ally_carry_ms_val) < 0.0005) {
                    x.* = .{};
                }
            }
            tb.settle();
        }
    }

    const my_pos = c.posOf(g, e);
    const my_face = if (g.w.get(e, .pos)) |p| p.face else 0;
    const dir = if (cursor.dist(my_pos) > 5.0) c.dirTo(my_pos, cursor) else Vec2.fromAngle(my_face);
    var spit_p = my_pos.add(dir.mul(160.0));
    if (!g.nav.walkable(spit_p)) spit_p = g.nav.snap(my_pos.add(dir.mul(80.0)));
    spit_p = c.kits.clampPos(g, target, spit_p);
    if (g.w.get(target, .pos)) |tp| {
        tp.p = spit_p;
        tp.prev = spit_p;
    }
    if (g.w.get(target, .mover)) |tm| c.movement.stop(tm);

    if (is_enemy) {
        const thp = g.w.get(target, .health);
        const tmax: f32 = if (thp) |hp| hp.max else 0;
        const dmg = 100.0 + 150.0 * @as(f32, @floatFromInt(rank - 1)) + 0.15 * tmax;
        d.f[wr_ignore_idx] = 0.06;
        g.hit(.{
            .src = e,
            .dst = target,
            .amount = dmg,
            .dtype = .magic,
            .flags = .{ .ability = true },
            .style = def.abilities[3].style,
        });
        _ = c.effect.applyCc(g, e, target, .stun, r_enemy_stun_dur, 0);
    } else {
        const my_ap: f32 = if (g.w.get(e, .stats)) |st| st.ap else 0;
        const shield_amt = 650.0 + 150.0 * @as(f32, @floatFromInt(rank - 1)) + my_ap;
        shieldUnitWithSrc(g, e, target, shield_amt, r_ally_shield_dur);
    }
    const spit_mouth = my_pos.add(dir.mul(45.0));
    g.emit(.{ .area = .{
        .p = spit_mouth,
        .dir = dir.angle(),
        .radius = 120,
        .a = &def.abilities[3],
        .src = e,
        .variant = if (is_enemy) 5 else 4,
    } });
    g.emit(.{ .area = .{
        .p = spit_p,
        .dir = dir.angle(),
        .radius = 160,
        .a = &def.abilities[3],
        .src = e,
        .variant = if (is_enemy) 3 else 2,
    } });
}

fn shieldUnitWithSrc(g: *Game, src: Entity, dst: Entity, amount: f32, dur: f32) void {
    if (amount <= 0 or dur <= 0 or g.aliveUnit(dst) == null) return;
    const b = g.w.get(dst, .buffs) orelse return;
    const amp: f32 = if (g.w.get(dst, .hero)) |dh| c.items.shieldAmp(dh) else 1.0;
    b.add(.{ .kind = .shield, .value = amount * amp, .time = dur, .dur = dur, .src = src });
    if (g.w.get(dst, .health)) |hp| {
        var total: f32 = 0;
        for (b.list) |x| if (x.kind == .shield and x.value > 0 and x.time > 0) {
            total += x.value;
        };
        hp.shield = total;
    }
}

fn findWalkableLanding(g: *Game, origin: Vec2, dest: Vec2, max_range: f32) Vec2 {
    const delta = dest.sub(origin);
    const raw_len = delta.len();
    const dir = if (raw_len < 1e-5) Vec2.init(1, 0) else delta.mul(1.0 / raw_len);
    var dist = @min(raw_len, max_range);
    while (dist > 25.0 and !g.nav.walkable(origin.add(dir.mul(dist)))) {
        dist -= 25.0;
    }
    const cand = origin.add(dir.mul(dist));
    return if (g.nav.walkable(cand)) cand else g.nav.snap(cand);
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    return switch (slot) {
        0 => 50.0 - 4.0 * @as(f32, @floatFromInt(h.rank[0] -| 1)),
        1 => 60.0 + 15.0 * @as(f32, @floatFromInt(h.rank[1] -| 1)),
        2 => 0,
        3 => if (c.dynConst(h).recast.active()) 0 else def.abilities[3].mana,
        else => 0,
    };
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.recast.active() and d.u[devour_enemy_u_idx] != 0) {
        s.ms *= 0.60;
    }
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    const st = g.w.get(e, .stats) orelse return .{};
    const existing = getStacks(h, target);
    const mult = @as(f32, @floatFromInt(@max(@as(u8, 1), existing)));
    return .{
        .magic_bonus = passivePerStack(h, st.*) * mult,
        .hit_style = .sunder,
    };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (g.aliveUnit(target) == null) return;
    const tu = g.w.get(target, .unit) orelse return;
    if (tu.kind.structure()) return;
    _ = addStack(g, e, h, target);
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    _ = dealt;
    if (tu.kind.structure() or !flags.ability or flags.proc) return;
    const d = c.dyn(h);
    if (d.f[q_flight_idx] <= 0 or d.f[wr_ignore_idx] > 0) return;
    d.f[q_flight_idx] = 0;

    const st = g.w.get(src, .stats) orelse return;
    const stacks = addStack(g, src, h, dst);
    const bonus = passivePerStack(h, st.*) * @as(f32, @floatFromInt(stacks));
    if (bonus > 0) {
        g.hit(.{
            .src = src,
            .dst = dst,
            .amount = bonus,
            .dtype = .magic,
            .flags = .{ .ability = true, .proc = true },
            .style = def.abilities[0].style,
        });
    }
    // Visual-only retracting tongue snapping from target back into Tahm's mouth.
    _ = c.projectile.spawnHoming(g, .{
        .src = src,
        .team = c.teamOf(g, src),
        .start = c.posOf(g, dst),
        .target = src,
        .speed = q_proj_speed * 1.15,
        .dmg = 0,
        .dtype = .magic,
        .flags = .{},
        .color = def.abilities[0].color,
        .size = q_width * 0.7,
        .blockable = false,
        .reflectable = false,
        .no_collide = true,
        .vfx_slot = 0,
        .vfx_variant = 1,
    });
    if (tu.kind == .hero) {
        if (g.w.get(src, .health)) |my_hp| {
            const r_idx = @as(f32, @floatFromInt(h.rank[0] -| 1));
            const base_heal = 10.0 + 5.0 * r_idx;
            const missing_pct = 0.05 + 0.005 * r_idx;
            const missing = @max(0.0, my_hp.max - my_hp.hp);
            _ = c.effect.healUnit(g, src, src, base_heal + missing_pct * missing);
        }
        const face = if (g.w.get(src, .pos)) |sp| sp.face else 0;
        g.emit(.{ .area = .{
            .p = c.posOf(g, src),
            .dir = face,
            .radius = 90,
            .a = &def.abilities[0],
            .src = src,
            .variant = 1,
        } });
    }
}

pub fn onHurt(g: *Game, e: Entity, h: *c.comp.Hero, max_hp: f32, dealt: f32, dtype: c.data.DamageType) void {
    _ = dtype;
    if (h.rank[2] == 0 or dealt <= 0) return;
    const pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);
    var nearby_heroes: u8 = 0;
    for (g.heroes[1 - my_team]) |fe| {
        if (g.aliveUnit(fe) != null and c.posOf(g, fe).dist(pos) <= e_ally_check_range) {
            nearby_heroes +|= 1;
        }
    }
    const r_idx = @as(f32, @floatFromInt(h.rank[2] -| 1));
    const store_frac = if (nearby_heroes >= 2)
        0.42 + 0.02 * r_idx
    else
        0.15 + 0.08 * r_idx;

    const d = c.dyn(h);
    d.f[grey_hp_idx] = @min(max_hp, d.f[grey_hp_idx] + dealt * store_frac);
    d.f[grey_delay_idx] = e_decay_delay;
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    return switch (slot) {
        2 => h.rank[2] > 0 and c.dynConst(h).f[grey_hp_idx] > 1.0,
        3 => if (c.dynConst(h).recast.active())
            true
        else
            !findDevourTarget(g, e, h, cursor orelse c.posOf(g, e)).isNone(),
        else => true,
    };
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    const d = c.dyn(h);
    if (slot == 3 and d.recast.active()) {
        const full_cd = d.recast.full_cd;
        d.recast.reset();
        spitOut(g, e, h, cursor);
        h.cd[3] = full_cd;
        h.cd_max[3] = @max(1.0, full_cd);
        return true;
    }
    return false;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const a = ctx.spell.def;
    const my_pos = c.posOf(g, e);
    const my_team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q - Tongue Lash: fast tethered linear projectile, slows, adds stack, heals on hero hit.
            const dir = c.dirTo(my_pos, ctx.cursor);
            const u_rad: f32 = if (g.w.get(e, .unit)) |u| u.radius else 45.0;
            const d = c.dyn(h);
            d.f[q_flight_idx] = 0.50;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = my_team,
                .start = my_pos.add(dir.mul(u_rad)),
                .dir = dir,
                .speed = q_proj_speed,
                .range = a.range,
                .width = q_width,
                .dmg = ctx.dmg,
                .dtype = .magic,
                .flags = .{ .ability = true },
                .pierce = false,
                .ability = a,
                .color = a.color,
                .size = q_width,
                .vfx_slot = 0,
                .hit_style = a.style,
            });
        },
        1 => {
            // W - Abyssal Dive: channel then emerge at destination, knocking up & damaging.
            const max_r = a.range + 50.0 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
            const landing = findWalkableLanding(g, my_pos, ctx.cursor, max_r);
            g.fx(landing, .{
                .kind = .telegraph_ring,
                .dur = w_dive_dur,
                .radius = w_radius,
                .team = my_team,
                .color = a.color,
            });
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnGroundZone(e, my_team, landing, w_radius, w_dive_dur, 0, 0, .magic)) |zi| {
                g.fields.list[zi].slot = 1;
                g.fields.list[zi].charge_dur = w_dive_dur * 0.48;
            }
            c.dyn(h).u[w_phase_u_idx] = 1;
            c.startChannel(h, 1, w_dive_dur, landing, .none, false);
        },
        2 => {
            // E - Thick Skin: convert stored grey health into a timed shield.
            const d = c.dyn(h);
            const shield_amt = d.f[grey_hp_idx];
            if (shield_amt > 0) {
                d.f[grey_hp_idx] = 0;
                d.u[e_shield_u_idx] = 1;
                shieldUnitWithSrc(g, e, e, shield_amt, e_shield_dur);
            }
        },
        3 => {
            // R - Devour: swallow ally (with shield) or 3-stack enemy hero for up to 3s.
            const target = findDevourTarget(g, e, h, ctx.cursor);
            if (target.isNone()) {
                h.cd[3] = 0;
                h.mp = @min(ctx.stats.mp, h.mp + a.mana);
                return;
            }
            const target_pos = c.posOf(g, target);
            const is_enemy = c.teamOf(g, target) != my_team;
            if (is_enemy) {
                clearStacks(g, e, h, target);
            }

            const d = c.dyn(h);
            d.ent[devour_ent_idx] = target;
            d.u[devour_vis_u_idx] = if (is_enemy) 2 else 1;
            d.u[devour_enemy_u_idx] = if (is_enemy) 1 else 0;
            d.u[devour_rank_u_idx] = ctx.spell.rank;

            if (g.w.get(target, .buffs)) |tb| {
                tb.add(.{ .kind = .stasis, .time = r_carry_dur + 0.5, .src = e });
                if (is_enemy) {
                    tb.add(.{ .kind = .suppress, .time = r_carry_dur + 0.5, .src = e });
                } else {
                    tb.add(.{ .kind = .ms, .value = r_ally_carry_ms_val, .time = r_carry_dur + 0.5, .dur = r_carry_dur + 0.5, .src = e });
                }
            }
            if (g.w.get(target, .pos)) |tp| {
                tp.p = my_pos;
                tp.prev = my_pos;
            }
            if (g.w.get(target, .mover)) |tm| c.movement.stop(tm);
            if (g.w.get(target, .order)) |to| to.* = .{};

            const full_cd = a.cooldown(ctx.spell.rank, ctx.stats);
            d.recast.arm(full_cd, r_carry_dur, 2);
            h.cd[3] = 0;
            h.cd_max[3] = @max(1.0, full_cd);
            const face = if (g.w.get(e, .pos)) |p| p.face else 0;
            g.emit(.{ .area = .{
                .p = my_pos.lerp(target_pos, 0.85),
                .dir = face,
                .radius = 140,
                .a = a,
                .src = e,
                .variant = if (is_enemy) 1 else 0,
            } });
        },
        else => {},
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = target;
    if (slot != 1) return;
    const st = g.w.get(e, .stats) orelse return;
    const a = &def.abilities[1];
    const rank = @max(@as(u8, 1), h.rank[1]);
    const landing = c.kits.clampPos(g, e, g.nav.snap(cursor));

    const d = c.dyn(h);
    d.u[w_phase_u_idx] = 0;
    g.fields.clearSlot(g, e, 1);

    if (g.w.get(e, .pos)) |pos| {
        pos.p = landing;
        pos.prev = landing;
    }
    if (g.w.get(e, .mover)) |m| c.movement.stop(m);

    // Carry devoured hero along through Abyssal Dive.
    if (d.recast.active() and !d.ent[devour_ent_idx].isNone()) {
        if (g.w.get(d.ent[devour_ent_idx], .pos)) |tp| {
            tp.p = landing;
            tp.prev = landing;
        }
    }

    const dmg = a.damage(rank, st.*);
    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), landing, w_radius, .{});
    var hero_hits: u8 = 0;
    d.f[wr_ignore_idx] = 0.06;
    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = a.style });
        _ = c.effect.applyCc(g, e, dst, .knockup, 1.0, 0);
        _ = addStack(g, e, h, dst);
        if (g.w.get(dst, .unit)) |tu| if (tu.kind == .hero) {
            hero_hits +|= 1;
        };
    }

    if (hero_hits > 0) {
        const refund = 0.40 + 0.025 * @as(f32, @floatFromInt(rank - 1));
        h.cd[1] *= @max(0.0, 1.0 - refund);
    }
    const face = if (g.w.get(e, .pos)) |p| p.face else 0;
    g.emit(.{ .area = .{ .p = landing, .dir = face, .radius = w_radius, .a = a, .src = e } });
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    if (d.f[q_flight_idx] > 0) d.f[q_flight_idx] = @max(0.0, d.f[q_flight_idx] - c.dt);
    if (d.f[wr_ignore_idx] > 0) d.f[wr_ignore_idx] = @max(0.0, d.f[wr_ignore_idx] - c.dt);

    if (d.channel.active and d.channel.slot == 1) {
        const elapsed = d.channel.dur - d.channel.t;
        d.u[w_phase_u_idx] = if (elapsed >= w_submerge_at) 2 else 1;
    } else if (d.u[w_phase_u_idx] != 0) {
        d.u[w_phase_u_idx] = 0;
        g.fields.clearSlot(g, e, 1);
    }

    if (d.u[e_shield_u_idx] != 0) {
        const has_shield = if (g.w.get(e, .buffs)) |bf| bf.has(.shield) else false;
        if (!has_shield) d.u[e_shield_u_idx] = 0;
    }

    for (0..taste_slots) |i| {
        if (d.ent[i].isNone()) continue;
        if (g.aliveUnit(d.ent[i]) == null) {
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
            continue;
        }
        d.f[i] -= c.dt;
        if (d.f[i] <= 0) {
            syncTasteBuff(g, e, d.ent[i], 0);
            d.ent[i] = .none;
            d.u[i] = 0;
            d.f[i] = 0;
        }
    }

    // Thick Skin out-of-combat grey health conversion to healing.
    if (d.f[grey_delay_idx] > 0) {
        d.f[grey_delay_idx] = @max(0.0, d.f[grey_delay_idx] - c.dt);
    } else if (d.f[grey_hp_idx] > 0) {
        if (g.w.get(e, .health)) |hp| {
            const decay = @min(d.f[grey_hp_idx], hp.max * 0.15 * c.dt);
            d.f[grey_hp_idx] -= decay;
            const heal_ratio = 0.45 + 0.1375 * @as(f32, @floatFromInt(h.rank[2] -| 1));
            _ = c.effect.healUnit(g, e, e, decay * heal_ratio);
        }
    }

    // Devour carry tether & expiry.
    if (d.recast.active()) {
        const target = d.ent[devour_ent_idx];
        if (target.isNone() or g.aliveUnit(target) == null) {
            const full_cd = d.recast.full_cd;
            d.recast.reset();
            d.ent[devour_ent_idx] = .none;
            d.u[devour_vis_u_idx] = 0;
            d.u[devour_enemy_u_idx] = 0;
            d.u[devour_rank_u_idx] = 0;
            h.cd[3] = full_cd;
            h.cd_max[3] = @max(1.0, full_cd);
        } else {
            const my_pos = c.posOf(g, e);
            if (g.w.get(target, .pos)) |tp| {
                tp.p = my_pos;
                tp.prev = my_pos;
            }
            if (g.w.get(target, .mover)) |tm| c.movement.stop(tm);
            if (g.w.get(target, .order)) |to| to.* = .{};

            if (d.recast.tick(c.dt)) |full_cd| {
                const face = if (g.w.get(e, .pos)) |p| p.face else 0;
                spitOut(g, e, h, my_pos.add(Vec2.fromAngle(face).mul(160.0)));
                h.cd[3] = full_cd;
                h.cd_max[3] = @max(1.0, full_cd);
            }
        }
    }
}

pub fn onDeath(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    d.u[w_phase_u_idx] = 0;
    d.u[e_shield_u_idx] = 0;
    g.fields.clearSlot(g, e, 1);
    if (d.recast.active()) {
        const full_cd = d.recast.full_cd;
        d.recast.reset();
        spitOut(g, e, h, c.posOf(g, e));
        h.cd[3] = full_cd;
        h.cd_max[3] = @max(1.0, full_cd);
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    const d = c.dynConst(h);
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        0 => if (dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        1 => if (dist > st.range + 100 and dist <= a.range * 0.9) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.35)) } });
            return true;
        },
        2 => if (d.f[grey_hp_idx] > my_hp.max * 0.12 and my_hp.hp < my_hp.max * 0.75) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = p } });
            return true;
        },
        3 => {
            if (d.recast.active()) {
                if (d.recast.elapsed >= 1.2) {
                    g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                    return true;
                }
                return false;
            }
            if (canCast(g, e, h, 3, tp) and (ehp.hp < ehp.max * 0.8 or my_hp.hp < my_hp.max * 0.6)) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "tahm_kench passive stacks, Q slow and heal, and R enemy devour stun" {
    const g = try c.testDuel(.tahm_kench);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6540, .y = 7000 });
    g.tick();

    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    // Damage Tahm Kench slightly to verify Q heal on hero hit.
    g.w.get(p, .health).?.hp = 1200;

    // Cast Q at foe -> tethered projectile adds 1 Acquired Taste stack, syncs mark buff, slows, heals on hero hit.
    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.45);
    try std.testing.expectEqual(@as(u8, 1), getStacks(ph, foe));
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stats));
    try std.testing.expect(g.w.get(p, .health).?.hp > 1200);

    // 2 basic attacks bring foe to 3 stacks.
    g.command(p, .{ .attack = foe });
    c.runSim(g, 2.6);
    g.command(p, .{ .stop = {} });
    try std.testing.expectEqual(@as(u8, 3), getStacks(ph, foe));

    // At 3 stacks, R is castable on enemy hero.
    try std.testing.expect(canCast(g, p, ph, 3, c.posOf(g, foe)));
    ph.mp = g.w.get(p, .stats).?.mp;
    const foe_hp_before_r = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);

    try std.testing.expect(c.dynConst(ph).recast.active());
    try std.testing.expectEqual(@as(u8, 2), c.dynConst(ph).u[devour_vis_u_idx]);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.suppress));

    // Recast R2 to spit out -> deals magic damage + 1.5s stun.
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expect(!c.dynConst(ph).recast.active());
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(ph).u[devour_vis_u_idx]);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before_r - 100);
}

test "tahm_kench W dive knockup cd refund and E thick skin shield" {
    const g = try c.testDuel(.tahm_kench);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 7000, .y = 7000 });
    g.tick();

    const ph = g.w.get(p, .hero).?;
    ph.mp = g.w.get(p, .stats).?.mp;

    // W dive onto foe -> dives in (phase 1), submerges (phase 2), emerges at 1.35s, knocks up & refunds 50% CD.
    const foe_hp_before = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 7000, .y = 7000 } } });
    c.runSim(g, 0.35);
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(ph).u[w_phase_u_idx]);
    try std.testing.expect(!g.w.get(foe, .buffs).?.has(.knockup));
    c.runSim(g, 0.50);
    try std.testing.expectEqual(@as(u8, 2), c.dynConst(ph).u[w_phase_u_idx]);
    c.runSim(g, 0.65);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(ph).u[w_phase_u_idx]);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp_before);
    try std.testing.expect(ph.cd[1] < 11.0);

    // E Thick Skin: take damage -> stores grey health -> cast E -> converts to shield.
    g.hit(.{ .src = foe, .dst = p, .amount = 500, .dtype = .physical, .flags = .{ .basic = true } });
    c.runSim(g, 0.05);
    try std.testing.expect(c.dynConst(ph).f[grey_hp_idx] > 50.0);
    g.command(p, .{ .cast = .{ .slot = 2, .at = c.posOf(g, p) } });
    c.runSim(g, 0.05);
    try std.testing.expect(g.w.get(p, .health).?.shield > 50.0);
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(ph).u[e_shield_u_idx]);
}
