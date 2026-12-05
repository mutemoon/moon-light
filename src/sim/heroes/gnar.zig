//! Gnar (纳尔) — Rage-driven dual-form yordle: agile Mini Gnar (Boomerang/Hyper/Hop) and tanky Mega Gnar (Wallop/GNAR! wall-slam).
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;

const max_rage: f32 = 100.0;
const full_rage_wait: f32 = 4.0;
const mega_duration: f32 = 15.0;
const tired_duration: f32 = 12.0;
const combat_decay_delay: f32 = 13.0;
const rage_decay_rate: f32 = 8.0;
const rage_gen_window: f32 = 2.0;
const boomerang_catch_refund: f32 = 0.45;
const boomerang_catch_dist: f32 = 140.0;
const hyper_dur: f32 = 3.0;
const hyper_ms_dur: f32 = 3.0;
const hyper_monster_cap: f32 = 300.0;
const hop_speed: f32 = 950.0;
const hop_bounce_range: f32 = 350.0;
const hop_radius: f32 = 150.0;
const hop_as_dur: f32 = 6.0;
const crunch_speed: f32 = 1000.0;
const crunch_radius: f32 = 275.0;
const gnar_throw_dist: f32 = 420.0;
const gnar_throw_speed: f32 = 1600.0;
const gnar_wall_step: f32 = 25.0;

/// Static hero definition for Gnar (Mini Form 0 / Mega Form 1).
pub const def: data.HeroDef = .{
    .name = "纳尔",
    .title = "迷失之牙",
    .role = "战士 / 坦克",
    .lore = "从远古冰封中苏醒的约德尔人，平时灵活敏捷，怒气满值时化身为暴怒的巨兽撕裂阵型。",
    .passive = .{ "狂怒基因", "攻击与受击积累怒气；满怒时施法或4秒后变身巨型纳尔（持续15秒并获得额外生命与双抗），结束后进入12秒疲惫期。" },
    .base = .{
        .hp = 540,
        .mp = 100,
        .hp_regen = 0.9,
        .mp_regen = 0,
        .ad = 60,
        .armor = 32,
        .mr = 30,
        .attack_speed = 0.625,
        .ms = 335,
        .range = 400,
    },
    .per = .{
        .hp = 86,
        .mp = 0,
        .hp_regen = 0.13,
        .ad = 3.3,
        .armor = 3.84,
        .mr = 1.35,
        .as_pct = 0.045,
    },
    .projectile_speed = 1600,
    .visual_base = .brawl,
    .resource = .fury,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_blade, .steelcaps, .trinity_force, .black_cleaver, .steraks_gage, .deaths_dance, .jaksho },
    .abilities = .{
        .{
            .name = "投掷回旋镖",
            .desc = "投出回旋镖对沿途敌人造成物理伤害与减速后飞回；接住回旋镖返还45%冷却。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 16,
            .cd_per = 1.5,
            .mana = 0,
            .dmg = 5,
            .dmg_per = 40,
            .ad = 1.15,
            .dtype = .physical,
            .range = 1125,
            .radius = 55,
            .speed = 1400,
            .windup = 0.25,
            .recover = 0.05,
            .cc = .slow,
            .cc_amt = 0.25,
            .cc_dur = 2.0,
        },
        .{
            .name = "亢奋",
            .desc = "被动：每3次普攻或技能命中同一目标造成目标最大生命值魔法伤害并获得移速爆发。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 0,
            .mana = 0,
            .dmg = 0,
            .dmg_per = 10,
            .ap = 1.0,
            .dtype = .magic,
        },
        .{
            .name = "跳跃",
            .desc = "跳向目标地点获得6秒攻速；若落点命中单位则向前二次弹跳并对落点范围造成伤害。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22,
            .cd_per = 2.5,
            .mana = 0,
            .dmg = 50,
            .dmg_per = 25,
            .dtype = .physical,
            .range = 475,
            .radius = 150,
            .speed = 950,
            .recover = 0.05,
            .buff_dur = 6.0,
        },
        .{
            .name = "呐啊！",
            .desc = "被动提升亢奋移速加成；满怒变身巨型纳尔后可主动将周围敌人砸向指针方向。",
            .kind = .special,
            .style = .ult_control,
            .cd = 90,
            .cd_per = 30,
            .mana = 0,
            .range = 475,
            .radius = 475,
        },
    },
    .alt_abilities = .{
        .{
            .name = "投掷巨石",
            .desc = "砸出巨石并在命中后爆裂，对范围敌人造成高额物理伤害与减速。",
            .kind = .special,
            .style = .bolt_phys,
            .cd = 16,
            .cd_per = 1.5,
            .mana = 0,
            .dmg = 25,
            .dmg_per = 45,
            .ad = 1.40,
            .dtype = .physical,
            .range = 1150,
            .radius = 70,
            .explode = 210,
            .speed = 1400,
            .windup = 0.35,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.35,
            .cc_dur = 2.0,
        },
        .{
            .name = "痛殴",
            .desc = "重锤前方直线区域造成物理伤害并眩晕1.25秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 7,
            .mana = 0,
            .dmg = 25,
            .dmg_per = 30,
            .ad = 1.0,
            .dtype = .physical,
            .range = 550,
            .radius = 110,
            .windup = 0.45,
            .recover = 0.10,
            .cc = .stun,
            .cc_amt = 1.0,
            .cc_dur = 1.25,
        },
        .{
            .name = "碾压",
            .desc = "跃起猛砸目标地点，对275范围内敌人造成物理伤害与减速。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 22,
            .cd_per = 2.5,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 35,
            .dtype = .physical,
            .range = 600,
            .radius = 275,
            .speed = 1000,
            .windup = 0.15,
            .recover = 0.10,
            .cc = .slow,
            .cc_amt = 0.35,
            .cc_dur = 2.0,
        },
        .{
            .name = "呐啊！",
            .desc = "将周围所有敌人向指针方向甩飞并减速；撞击地形墙壁的敌人将被眩晕并承受额外伤害。",
            .kind = .special,
            .style = .ult_control,
            .cd = 90,
            .cd_per = 30,
            .mana = 0,
            .dmg = 200,
            .dmg_per = 100,
            .ad = 0.80,
            .ap = 0.50,
            .dtype = .physical,
            .range = 475,
            .radius = 475,
            .windup = 0.25,
            .recover = 0.15,
            .cc = .slow,
            .cc_amt = 0.45,
            .cc_dur = 2.5,
        },
    },
    .alt_form = .{
        .range_delta = -325,
        .proj_speed = 0,
        .stats = .{ .hp = 350, .ad = 35, .armor = 30, .mr = 30, .ms = -15 },
    },
};

fn levelTier(level: u8) f32 {
    if (level >= 11) return 2.0;
    if (level >= 6) return 1.0;
    return 0.0;
}

fn grantHyperMs(g: *Game, e: Entity, h: *const comp.Hero) void {
    const b = g.w.get(e, .buffs) orelse return;
    const ms_pct = 0.20 + 0.20 * @as(f32, @floatFromInt(@min(h.rank[3], 3)));
    b.add(.{ .kind = .ms, .value = ms_pct, .time = hyper_ms_dur, .dur = hyper_ms_dur });
}

fn addRage(h: *comp.Hero, amount: f32) void {
    const d = c.dyn(h);
    if (h.spell.form != 0 or d.f[2] > 0) return;
    d.f[3] = combat_decay_delay;
    d.f[7] = rage_gen_window;
    h.mp = @min(max_rage, h.mp + amount);
    if (h.mp >= max_rage and d.f[0] <= 0) d.f[0] = full_rage_wait;
}

fn transformToMega(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.spell.form == 1) return;
    const d = c.dyn(h);
    d.f[0] = 0;
    d.f[1] = mega_duration;
    d.f[7] = 0;
    d.u[6] = 0;
    h.mp = max_rage;
    c.spellbook.toggleForm(g, e);
    if (g.w.get(e, .health)) |hp| {
        const bonus_hp = def.alt_form.?.stats.hp;
        const pct = c.std.math.clamp(hp.hp / @max(1.0, hp.max), 0.0, 1.0);
        hp.max += bonus_hp;
        const heal_amt = bonus_hp * pct;
        hp.hp = @min(hp.max, hp.hp + heal_amt);
        if (heal_amt > 0) g.emit(.{ .heal = .{ .p = c.posOf(g, e), .amount = heal_amt } });
    }
}

fn revertToMini(g: *Game, e: Entity, h: *comp.Hero) void {
    if (h.spell.form == 0) return;
    const d = c.dyn(h);
    d.f[1] = 0;
    d.f[2] = tired_duration;
    d.f[3] = 0;
    d.f[7] = 0;
    d.u[6] = 0;
    h.mp = 0;
    c.spellbook.toggleForm(g, e);
    if (g.w.get(e, .health)) |hp| {
        const bonus_hp = def.alt_form.?.stats.hp;
        const pct = c.std.math.clamp(hp.hp / @max(1.0, hp.max), 0.0, 1.0);
        hp.max = @max(1.0, hp.max - bonus_hp);
        hp.hp = @max(1.0, hp.max * pct);
    }
    if (h.rank[1] > 0) grantHyperMs(g, e, h);
}

fn applyHyperStack(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit) void {
    const d = c.dyn(h);
    var slot_idx: usize = 0;
    var found = false;
    var empty_idx: ?usize = null;
    var oldest_t: f32 = c.std.math.floatMax(f32);
    for (0..3) |i| {
        if (!d.ent[1 + i].isNone() and d.ent[1 + i].eql(dst) and d.f[4 + i] > 0) {
            slot_idx = i;
            found = true;
            break;
        }
        if (d.ent[1 + i].isNone() or d.f[4 + i] <= 0) {
            if (empty_idx == null) empty_idx = i;
        } else if (d.f[4 + i] < oldest_t) {
            oldest_t = d.f[4 + i];
            slot_idx = i;
        }
    }
    if (!found) {
        slot_idx = empty_idx orelse slot_idx;
        d.ent[1 + slot_idx] = dst;
        d.u[3 + slot_idx] = 0;
    }
    d.u[3 + slot_idx] += 1;
    d.f[4 + slot_idx] = hyper_dur;
    if (d.u[3 + slot_idx] < 3) return;

    d.ent[1 + slot_idx] = .none;
    d.u[3 + slot_idx] = 0;
    d.f[4 + slot_idx] = 0;

    const r: f32 = @floatFromInt(h.rank[1] -| 1);
    const dst_max = if (g.w.get(dst, .health)) |dhp| dhp.max else 0;
    const st = g.w.get(src, .stats).?.*;
    var hyper_dmg = 10.0 * r + (0.06 + 0.02 * r) * dst_max + st.ap;
    if (tu.kind.wild()) hyper_dmg = @min(hyper_dmg, hyper_monster_cap);
    g.hit(.{ .src = src, .dst = dst, .amount = hyper_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .bolt_magic });
    grantHyperMs(g, src, h);
}

fn hopDamage(ctx: *const comp.Health, rank: u8) f32 {
    const r: f32 = @floatFromInt(rank -| 1);
    return 50.0 + 25.0 * r + 0.06 * ctx.max;
}

fn crunchDamage(hp: *const comp.Health, rank: u8) f32 {
    const r: f32 = @floatFromInt(rank -| 1);
    return 80.0 + 35.0 * r + 0.06 * hp.max;
}

fn findBounceUnit(g: *Game, self: Entity, center: Vec2, radius: f32) bool {
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        if (r.e.eql(self)) continue;
        const u = r.get(.unit);
        if (!u.alive or u.kind.structure() or c.kits.realmIsolated(g, self, r.e)) continue;
        if (r.get(.pos).p.dist(center) <= radius + u.radius) return true;
    }
    return false;
}

/// Adjusts attack range (400..500 in Mini Gnar, 175 in Mega via alt_form delta -325) and Mini Gnar bonus MS/AS.
pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    if (h.spell.form == 0) {
        s.range += c.effect.levelLerp(h.level, 0.0, 100.0);
        s.ms += 10.0;
        s.as_pct += 0.015 * @as(f32, @floatFromInt(h.level -| 1));
    } else {
        // Keep base 500 pre-delta so alt_form.range_delta (-325) lands cleanly at 175 melee range.
        s.range += 100.0;
    }
}

/// Blocks Mini W (passive Hyper) and Mini R (Mega-only) active casts while in Mini form.
pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    if (h.spell.form == 0 and (slot == 1 or slot == 3)) return false;
    return true;
}

/// When Mini Gnar hits 100 Rage, casting any leveled ability immediately transforms to Mega Gnar and casts its Mega version.
pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    if (h.spell.form != 0 or h.mp < max_rage or slot >= 4) return false;
    if (h.rank[slot] == 0 or h.spell.alt_cd[slot] > 0) return false;
    const b = g.w.get(e, .buffs) orelse return false;
    const m = g.w.get(e, .mover) orelse return false;
    if (b.has(.stasis) or c.effect.blocksCast(b) or h.cast_lock > 0 or m.dash_t > 0) return false;

    transformToMega(g, e, h);
    c.abilities.cast(g, e, slot, cursor);
    return true;
}

/// Manages Rage initialization, Rage Gen/decay, Mega transform timers, boomerang catches, Hyper decay, and Hop/Crunch landings.
pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    if (d.u[0] == 0) {
        d.u[0] = 1;
        h.mp = 0;
    }

    if (d.f[2] > 0) d.f[2] = @max(0, d.f[2] - c.dt);

    if (h.spell.form == 0) {
        if (d.f[7] > 0 and d.f[2] <= 0) {
            d.f[7] = @max(0, d.f[7] - c.dt);
            const gen_rate = (4.0 + 3.5 * levelTier(h.level)) / rage_gen_window;
            h.mp = @min(max_rage, h.mp + gen_rate * c.dt);
        }
        if (h.mp >= max_rage) {
            if (d.f[0] <= 0) d.f[0] = full_rage_wait;
            d.f[0] -= c.dt;
            if (d.f[0] <= 0) transformToMega(g, e, h);
        } else {
            d.f[0] = 0;
            if (d.f[3] > 0) {
                d.f[3] = @max(0, d.f[3] - c.dt);
            } else if (h.mp > 0) {
                h.mp = @max(0, h.mp - rage_decay_rate * c.dt);
            }
        }
    } else {
        d.f[1] -= c.dt;
        h.mp = @max(0.0, max_rage * (d.f[1] / mega_duration));
        if (d.f[1] <= 0) revertToMini(g, e, h);
    }

    // Track Hyper 3s stack timers.
    for (0..3) |i| {
        if (d.f[4 + i] <= 0) continue;
        d.f[4 + i] -= c.dt;
        if (d.f[4 + i] <= 0 or g.aliveUnit(d.ent[1 + i]) == null) {
            d.f[4 + i] = 0;
            d.u[3 + i] = 0;
            d.ent[1 + i] = .none;
        }
    }

    // Track Boomerang Throw catch for 45% CD refund.
    if (d.u[1] != 0) {
        if (g.w.get(d.ent[0], .proj)) |p| {
            if (p.mode == .boomerang_back) d.u[2] = 1;
            d.pt[0] = c.posOf(g, d.ent[0]);
        } else {
            if (d.u[2] != 0 and d.pt[0].dist(c.posOf(g, e)) <= boomerang_catch_dist) {
                if (h.spell.form == 0) {
                    h.cd[0] = @max(0.0, h.cd[0] - h.cd_max[0] * boomerang_catch_refund);
                } else {
                    h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - h.spell.alt_cd_max[0] * boomerang_catch_refund);
                }
            }
            d.ent[0] = .none;
            d.u[1] = 0;
            d.u[2] = 0;
        }
    }

    // Resolve Mini Hop / Mega Crunch landing impacts.
    if (d.u[6] != 0) {
        const m = g.w.get(e, .mover) orelse return;
        if (m.dash_t <= 0) {
            const pos = c.posOf(g, e);
            const hp = g.w.get(e, .health) orelse return;
            if (d.u[6] == 1 or d.u[6] == 2) {
                const is_first = d.u[6] == 1;
                d.u[6] = 0;
                const a = &def.abilities[2];
                g.emit(.{ .area = .{ .p = pos, .dir = d.pt[1].angle(), .radius = hop_radius, .a = a, .src = e } });
                _ = c.circleHit(g, e, pos, hop_radius, a, hopDamage(hp, h.rank[2]), .none, 0, 0, .{});
                if (is_first and findBounceUnit(g, e, pos, hop_radius)) {
                    const next_cursor = pos.add(d.pt[1].mul(hop_bounce_range));
                    if (c.effect.dashUnit(g, e, .{ .cursor = next_cursor, .range = hop_bounce_range, .speed = hop_speed, .wall_mode = .cross_if_landable })) {
                        d.u[6] = 2;
                    }
                }
            } else if (d.u[6] == 3) {
                d.u[6] = 0;
                const a = &def.alt_abilities.?[2];
                g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = crunch_radius, .a = a, .src = e } });
                _ = c.circleHit(g, e, pos, crunch_radius, a, crunchDamage(hp, h.rank[2]), .slow, a.cc_dur, a.cc_amt, .{});
            }
        }
    }
}

/// Builds Rage when dealing damage in Mini Gnar and applies Hyper stacks.
pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = dealt;
    if (flags.proc or h.spell.form != 0) return;
    const tier = levelTier(h.level);
    const rage_gain: f32 = if (tu.kind == .hero) (4.0 + 2.0 * tier) else (2.0 + tier);
    addRage(h, rage_gain);
    if (!tu.kind.structure() and h.rank[1] > 0) applyHyperStack(g, src, dst, h, tu);
}

/// Builds Rage when taking damage in Mini Gnar.
pub fn onHurt(g: *Game, e: Entity, h: *comp.Hero, max_hp: f32, dealt: f32, dtype: data.DamageType) void {
    _ = g;
    _ = e;
    _ = max_hp;
    _ = dtype;
    if (h.spell.form != 0 or dealt <= 0) return;
    addRage(h, 2.5);
}

/// Executes Mini Gnar and Mega Gnar abilities.
pub fn special(ctx: c.kit_api.CastCtx) void {
    if (ctx.spell.def == &def.abilities[ctx.slot]) {
        castMini(ctx);
    } else {
        castMega(ctx);
    }
}

fn castMini(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.slot) {
        0 => {
            const rad = if (ctx.g.w.get(ctx.e, .unit)) |u| u.radius else 0;
            d.ent[0] = c.projectile.spawnBoomerang(ctx.g, .{
                .src = ctx.e,
                .team = c.teamOf(ctx.g, ctx.e),
                .start = pos.add(dir.mul(rad)),
                .dir = dir,
                .speed = a.speed,
                .range = a.range,
                .width = a.radius,
                .dmg = ctx.dmg,
                .return_dmg = ctx.dmg * 0.5,
                .dtype = .physical,
                .return_dtype = .physical,
                .pierce = true,
                .ability = a,
                .color = a.color,
            });
            d.pt[0] = pos;
            d.u[1] = 1;
            d.u[2] = 0;
        },
        2 => {
            if (ctx.g.w.get(ctx.e, .buffs)) |b| {
                const as_bonus = 0.20 + 0.10 * @as(f32, @floatFromInt(ctx.spell.rank -| 1));
                b.add(.{ .kind = .stats, .stats = .{ .as_pct = as_bonus }, .time = hop_as_dur });
            }
            d.pt[1] = dir;
            if (c.effect.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = a.range, .speed = a.speed, .wall_mode = .cross_if_landable })) {
                d.u[6] = 1;
            }
        },
        else => {},
    }
}

fn castMega(ctx: c.kit_api.CastCtx) void {
    const a = ctx.spell.def;
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const dir = c.dirTo(pos, ctx.cursor);
    switch (ctx.slot) {
        0 => {
            _ = c.fireBolt(ctx.g, ctx.e, ctx.cursor, a, ctx.dmg, a.speed, a.range, a.radius, false);
        },
        1 => {
            const angle = dir.angle();
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = a.range, .a = a, .src = ctx.e } });
            _ = c.rectHit(ctx.g, ctx.e, pos, angle, a.range, a.radius, a, ctx.dmg, .stun, a.cc_dur, 1.0);
        },
        2 => {
            if (c.effect.dashUnit(ctx.g, ctx.e, .{ .cursor = ctx.cursor, .range = a.range, .speed = crunch_speed, .wall_mode = .cross_if_landable })) {
                d.u[6] = 3;
            }
        },
        3 => castGnarUlt(ctx, pos, dir),
        else => {},
    }
}

fn castGnarUlt(ctx: c.kit_api.CastCtx, pos: Vec2, dir: Vec2) void {
    const a = ctx.spell.def;
    const team = c.teamOf(ctx.g, ctx.e);
    const r: f32 = @floatFromInt(ctx.spell.rank -| 1);
    const slow_amt = 0.45 + 0.10 * r;
    const stun_dur = 1.25 + 0.25 * r;
    const wall_bonus = 100.0 + 50.0 * r + 0.40 * ctx.stats.ad;
    ctx.g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = a.radius, .a = a, .src = ctx.e } });

    const targets = c.effect.queryCircle(ctx.g, ctx.e, team, pos, a.radius, .{});
    for (targets.slice()) |dst| {
        ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = ctx.dmg, .dtype = .physical, .flags = .{ .ability = true }, .style = a.style });
        _ = c.effect.applyCc(ctx.g, ctx.e, dst, .slow, a.cc_dur, slow_amt);

        const b = ctx.g.w.get(dst, .buffs);
        if (b != null and (b.?.has(.unstoppable) or b.?.has(.stasis))) continue;
        const tp = c.posOf(ctx.g, dst);
        var moved: f32 = 0;
        var hit_wall = false;
        while (moved < gnar_throw_dist) : (moved += gnar_wall_step) {
            const probe = tp.add(dir.mul(moved + gnar_wall_step));
            if (!ctx.g.nav.walkable(probe)) {
                hit_wall = true;
                break;
            }
        }
        if (ctx.g.w.get(dst, .mover)) |dm| {
            if (moved > 0) {
                const land = c.kits.clampPos(ctx.g, dst, tp.add(dir.mul(moved)));
                c.movement.dashTo(dm, tp, land, gnar_throw_speed, 255);
            }
        }
        if (hit_wall) {
            _ = c.effect.applyCc(ctx.g, ctx.e, dst, .stun, stun_dur, 1.0);
            ctx.g.hit(.{ .src = ctx.e, .dst = dst, .amount = wall_bonus, .dtype = .physical, .flags = .{ .ability = true, .proc = true }, .style = a.style });
        }
    }
}

/// Custom bot combo: Mini Gnar kites with Q/E and unleashes Mega R -> W -> Q -> E engage at 100 Rage.
pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    _ = st;
    if (h.spell.form == 0) {
        if (h.mp >= max_rage and slot == 3 and dist <= 450) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        }
        switch (slot) {
            0 => if (dist <= a.range * 0.92) {
                g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
                return true;
            },
            2 => if ((ehp.hp < ehp.max * 0.45 and dist <= 475) or dist < 220) {
                const dst = if (dist < 220) p.add(c.dirTo(tp, p).mul(350)) else tp;
                g.command(e, .{ .cast = .{ .slot = 2, .at = dst } });
                return true;
            },
            else => {},
        }
        return false;
    }
    switch (slot) {
        2 => if (dist > 180 and dist <= a.range) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (dist <= 440) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
            return true;
        },
        1 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp.add(vel.mul(0.15)) } });
            return true;
        },
        0 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.25)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "gnar kit" {
    const std = c.std;
    try std.testing.expectEqual(data.ResourceKind.fury, def.resource);
    try std.testing.expect(def.alt_abilities != null);
    try std.testing.expect(def.alt_form != null);
    try std.testing.expectEqual(@as(f32, -325), def.alt_form.?.range_delta);
    try std.testing.expectEqual(@as(f32, 0), def.alt_form.?.proj_speed);
    try std.testing.expectEqual(@as(f32, 350), def.alt_form.?.stats.hp);

    if (@hasField(data.HeroKind, "gnar")) {
        const g = try c.testDuel(@field(data.HeroKind, "gnar"));
        defer g.destroy();
        const h = g.w.get(g.player, .hero).?;
        try std.testing.expectEqual(@as(f32, 0), h.mp);
        try std.testing.expectEqual(@as(f32, 500), g.w.get(g.player, .stats).?.range);

        const enemy = g.heroes[1][0];
        const p = c.posOf(g, g.player);
        g.teleport(enemy, p.add(.{ .x = 300, .y = 0 }));
        const ehp = g.w.get(enemy, .health).?;
        const before = ehp.hp;

        // 3 Hyper hits proc % max HP magic damage + MS burst.
        g.command(g.player, .{ .cast = .{ .slot = 0, .at = c.posOf(g, enemy) } });
        c.runSim(g, 0.4);
        g.command(g.player, .{ .attack = enemy });
        c.runSim(g, 1.5);
        try std.testing.expect(ehp.hp < before);
        try std.testing.expect(h.mp > 0);

        // Full Rage transforms to Mega Gnar on next ability cast and grants Mega R wall-slam stun.
        h.mp = max_rage;
        g.teleport(enemy, p.add(.{ .x = 200, .y = 0 }));
        g.command(g.player, .{ .cast = .{ .slot = 3, .at = p.add(.{ .x = 600, .y = 0 }) } });
        c.runSim(g, 0.4);
        try std.testing.expectEqual(@as(u8, 1), h.spell.form);
        try std.testing.expectEqual(@as(f32, 175), g.w.get(g.player, .stats).?.range);
    } else {
        const g = try c.testDuel(.ash);
        defer g.destroy();
        const h = g.w.get(g.player, .hero).?;
        const enemy = g.heroes[1][0];
        h.kit.dyn.u[0] = 1;
        h.mp = 0;

        // Verify stats scaling for Mini (500 at lv18) vs Mega (175).
        var st_mini = def.base;
        stats(h, &st_mini);
        try std.testing.expectEqual(@as(f32, 500), st_mini.range);

        // Verify 3-stack Hyper proc deals magic damage and grants MS.
        const eu = g.w.get(enemy, .unit).?;
        applyHyperStack(g, g.player, enemy, h, eu);
        applyHyperStack(g, g.player, enemy, h, eu);
        try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.u[3]);
        applyHyperStack(g, g.player, enemy, h, eu);
        try std.testing.expect(g.w.get(g.player, .buffs).?.has(.ms));

        // Verify Mega transform, Rage drain, and Tired revert.
        h.mp = max_rage;
        transformToMega(g, g.player, h);
        try std.testing.expectEqual(@as(u8, 1), h.spell.form);
        revertToMini(g, g.player, h);
        try std.testing.expectEqual(@as(u8, 0), h.spell.form);
        try std.testing.expect(h.kit.dyn.f[2] > 0);
        addRage(h, 50);
        try std.testing.expectEqual(@as(f32, 0), h.mp);
    }
}
