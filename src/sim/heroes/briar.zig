//! Briar — The Restrained Hunger (clean-room kit implementation).
const c = @import("common.zig");
const style = @import("../../style.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

// dyn.f[0]:  W (Blood Frenzy) remaining duration
// dyn.f[1]:  Q cast rank (1..5)
// dyn.f[2]:  E (Chilling Scream) remaining max charge time (1.0 -> 0.0)
// dyn.f[3]:  E heal tick accumulator (0.25s intervals)
// dyn.f[4]:  R (Hematomania) remaining duration
// dyn.f[5]:  R hemolith projectile remaining range
// dyn.f[6]:  Passive cached missing HP fraction (0..1)
// dyn.f[7]:  Passive cached bonus HP
// dyn.f[8]:  R cast rank (1..3)
// dyn.f[9]:  R windup telegraph emitted latch (0/1)
// dyn.pt[0]: E scream aim target
// dyn.pt[1]: R hemolith projectile position
// dyn.pt[2]: R hemolith projectile unit direction
// dyn.ent[0]: R marked prey target
// dyn.ent[1]: Q dash target entity
// dyn.ent[2]: R visual hemolith projectile entity
// dyn.u[0]:  1 when W2 (Snack Attack) is available during Frenzy/Hematomania
// dyn.u[1]:  1 when Q targeted a non-hero during Frenzy (prioritize non-heroes)
// dyn.u[2]:  1 when next basic attack is empowered Snack Attack bite
// dyn.u[3]:  1 during the tick Snack Attack lands (heals from damage dealt)
// dyn.u[4]:  1 while E (Chilling Scream) is charging
// dyn.u[5]:  1 while flying to R-marked prey (CC-immune)
// dyn.u[6]:  1 while Q (Head Rush) leap dash is in flight
// dyn.u[7]:  1 while W1 (Blood Frenzy) initial dash is in flight

pub const def: c.data.HeroDef = .{
    .name = "Briar",
    .title = "受约束的饥饿",
    .role = "Diver",
    .lore = "挣脱血石枷锁的饥饿血魔，在血之狂怒中失控噬咬猎物，并以赤红诅咒维系不灭生机。",
    .passive = .{
        "赤红诅咒",
        "无基础生命回复，随已损失生命值与额外生命提升所有治疗效果；普攻与技能施加5秒流血（至多5层）并回复生命，目标流血期间阵亡则吸取剩余伤害125%的生命。",
    },
    .base = .{
        .hp = 625,
        .mp = 0,
        .hp_regen = 0,
        .mp_regen = 0,
        .ad = 60,
        .armor = 30,
        .mr = 32,
        .attack_speed = 0.644,
        .ms = 340,
        .range = 125,
    },
    .per = .{
        .hp = 109.893,
        .hp_regen = 0,
        .ad = 2.892,
        .armor = 5.205,
        .mr = 2.371,
        .as_pct = 0.02,
    },
    .projectile_speed = 0,
    .visual_base = .brawl,
    .resource = .none,
    .skill_order = .{ 1, 0, 2 },
    .build = &.{ .sundered_sky, .black_cleaver, .merc_treads, .deaths_dance, .steraks_gage, .spirit_visage },
    .abilities = .{
        .{
            .name = "头部冲撞",
            .desc = "消耗5%当前生命，跃向目标单位造成物理伤害、触发攻击特效、眩晕0.85秒并削减双抗5秒，同时重置普攻计时。",
            .kind = .special,
            .style = .dash_strike,
            .cd = 13,
            .cd_per = 1,
            .mana = 0,
            .dmg = 60,
            .dmg_per = 25,
            .ap = 0.60,
            .dtype = .physical,
            .range = 475,
            .windup = 0,
            .recover = 0.15,
        },
        .{
            .name = "血之狂怒",
            .desc = "消耗5%当前生命向前突进并进入5秒血之狂怒，攻速移速提升且普攻无法取消前摇并溅射；可重施零食攻击强化下次噬咬回血。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 14,
            .cd_per = 1,
            .mana = 0,
            .range = 300,
            .radius = 1000,
            .windup = 0,
            .recover = 0.15,
        },
        .{
            .name = "寒冰尖啸",
            .desc = "消耗5%当前生命并解除狂怒，蓄力最多1秒获得35%减伤与持续回血；释放造成魔法伤害与80%减速，满蓄击退撞墙造成额外伤害与眩晕。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 16,
            .cd_per = 0,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 35,
            .ap = 1.0,
            .dtype = .magic,
            .range = 600,
            .radius = 190,
            .windup = 0,
            .recover = 0.15,
        },
        .{
            .name = "必死决议",
            .desc = "消耗5%当前生命踢出远距血石标记首个命中英雄，清除自身控制并免疫控制飞向猎物，落地引爆恐惧周围敌人并进入狂血状态。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 20,
            .mana = 0,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 1.30,
            .dtype = .magic,
            .range = 12000,
            .radius = 575,
            .speed = 2000,
            .windup = 1.25,
            .recover = 0.25,
        },
    },
};

const q_shred_table = [_]f32{ 0.10, 0.125, 0.15, 0.175, 0.20 };
const w_as_table = [_]f32{ 0.55, 0.65, 0.75, 0.85, 0.95 };
const w_ms_table = [_]f32{ 0.24, 0.33, 0.42, 0.51, 0.60 };
const w_cleave_table = [_]f32{ 0.60, 0.70, 0.80, 0.90, 1.00 };
const w2_hero_flat = [_]f32{ 5, 20, 35, 50, 65 };
const w2_creep_flat = [_]f32{ 5.5, 22, 38.5, 55, 71.5 };
const w2_heal_pct = [_]f32{ 0.24, 0.28, 0.32, 0.36, 0.40 };
const e_heal_pct = [_]f32{ 0.02, 0.02875, 0.0325, 0.03625, 0.04 };
const e_max_dmg = [_]f32{ 80, 115, 150, 185, 220 };
const e_wall_dmg = [_]f32{ 140, 215, 290, 365, 440 };
const r_res_table = [_]f32{ 10, 20, 30 };
const r_ls_table = [_]f32{ 0.10, 0.15, 0.20 };
const r_exp_dmg = [_]f32{ 150, 250, 350 };

fn baseAdAtLevel(level: u8) f32 {
    return def.base.ad + def.per.ad * @as(f32, @floatFromInt(level -| 1));
}

fn baseHpAtLevel(level: u8) f32 {
    return def.base.hp + def.per.hp * @as(f32, @floatFromInt(level -| 1));
}

fn frenzyActive(h: *const c.comp.Hero) bool {
    return h.kit.dyn.f[0] > 0 or h.kit.dyn.f[4] > 0;
}

pub fn healAmp(h: *const c.comp.Hero) f32 {
    const miss = std.math.clamp(h.kit.dyn.f[6], 0.0, 1.0);
    const bonus_hp_100 = @max(0.0, h.kit.dyn.f[7]) / 100.0;
    return 1.0 + miss * (0.40 + 0.02 * bonus_hp_100);
}

pub fn ghost(h: *const c.comp.Hero) bool {
    return frenzyActive(h);
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (h.kit.dyn.u[2] == 1) 50.0 else 0.0;
}

pub fn canCastDuringDash(_: *const c.comp.Hero, slot: u8) bool {
    return slot == 0 or slot == 3;
}

pub fn empoweredAttack(_: *const Game, _: Entity, h: *const c.comp.Hero) bool {
    return frenzyActive(h) or h.kit.dyn.u[2] == 1;
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (frenzyActive(h) and h.rank[1] > 0) {
        const w_idx = c.rankIdx(h.rank[1], 5);
        s.as_pct += w_as_table[w_idx];
        s.ms *= (1.0 + w_ms_table[w_idx]);
    }
    if (h.kit.dyn.f[4] > 0 and h.rank[3] > 0) {
        const r_idx = c.rankIdx(h.rank[3], 3);
        s.armor += r_res_table[r_idx];
        s.mr += r_res_table[r_idx];
        s.lifesteal += r_ls_table[r_idx];
    }
}

pub fn damageMult(_: *const Game, _: Entity, h: *const c.comp.Hero, _: c.data.DamageType) f32 {
    return if (h.kit.dyn.u[4] == 1) 0.65 else 1.0;
}

pub fn onIncomingCc(_: *const Game, _: Entity, h: *c.comp.Hero, _: c.data.Cc) bool {
    return h.kit.dyn.u[5] == 1;
}

pub fn onMoveOrder(g: *Game, e: Entity, _: Vec2) bool {
    const h = g.w.get(e, .hero) orelse return false;
    return frenzyActive(h) or h.kit.dyn.u[4] == 1 or h.kit.dyn.u[5] == 1;
}

pub fn onAbilityCast(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot >= 4) return;
    if (g.w.get(e, .health)) |hp| {
        hp.hp = @max(1.0, hp.hp * 0.95);
    }
    if (slot == 2) {
        // Casting E immediately terminates Blood Frenzy / Hematomania.
        h.kit.dyn.f[0] = 0;
        h.kit.dyn.f[4] = 0;
        h.kit.dyn.u[0] = 0;
        h.kit.dyn.u[2] = 0;
        h.kit.dyn.u[7] = 0;
    }
}

fn findQTarget(g: *Game, e: Entity, cursor: ?Vec2) Entity {
    const pos = c.posOf(g, e);
    const u = g.w.get(e, .unit) orelse return .none;
    const list = c.effect.queryCircle(g, e, u.team, pos, 475.0, .{});
    if (list.len == 0) return .none;
    if (cursor) |cur| {
        var best: Entity = .none;
        var bd: f32 = std.math.floatMax(f32);
        for (list.slice()) |dst| {
            const d = c.posOf(g, dst).dist(cur);
            if (d < bd) {
                bd = d;
                best = dst;
            }
        }
        return best;
    }
    return c.nearestEnemy(g, e, pos, 475.0);
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    if (h.kit.dyn.u[4] == 1 or h.kit.dyn.u[5] == 1) return false;
    if (slot == 0) return !findQTarget(g, e, cursor).isNone();
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    // E recast cannot be interrupted by CC; W2 recast respects cast-blocking CC.
    if (slot == 2 and h.kit.dyn.u[4] == 1) {
        releaseScream(g, e, h);
        return true;
    }
    if (g.w.get(e, .buffs)) |b| if (c.effect.blocksCast(b)) return false;
    if (slot == 1 and frenzyActive(h) and h.kit.dyn.u[0] == 1 and h.rank[1] > 0) {
        h.kit.dyn.u[0] = 0;
        h.kit.dyn.u[2] = 1;
        if (g.w.get(e, .attack)) |at| {
            at.cd = 0;
            at.windup = 0;
        }
        return true;
    }
    return false;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    if (h.kit.dyn.u[2] != 1) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    const tu = g.w.get(target, .unit) orelse return .{};
    if (tu.kind.structure()) return .{};
    const dhp = g.w.get(target, .health) orelse return .{};
    const r_idx = c.rankIdx(h.rank[1], 5);
    const bonus_ad = @max(0.0, st.ad - baseAdAtLevel(h.level));
    const miss_hp = @max(0.0, dhp.max - dhp.hp);

    var extra: f32 = 0;
    if (tu.kind == .hero) {
        const flat = w2_hero_flat[r_idx] + 0.05 * st.ad;
        const miss_pct = 0.09 + 0.02 * (bonus_ad / 100.0);
        extra = flat + miss_hp * miss_pct;
    } else {
        const flat = w2_creep_flat[r_idx] + 0.055 * st.ad;
        const miss_pct = 0.09 + 0.0275 * (bonus_ad / 100.0);
        extra = flat + @min(400.0, miss_hp * miss_pct);
    }
    return .{ .extra_phys = extra, .hit_style = .buff_haste };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const my_pos = c.posOf(g, e);
    const tp_hit = c.posOf(g, target);
    const atk_dir = c.dirTo(my_pos, tp_hit).angle();
    if (h.kit.dyn.u[2] == 1) {
        h.kit.dyn.u[2] = 0;
        h.kit.dyn.u[3] = 1;
        if (g.w.get(e, .health)) |hp| {
            _ = c.effect.healUnit(g, e, e, hp.max * 0.05);
        }
        g.emit(.{ .area = .{ .p = tp_hit, .dir = atk_dir, .radius = 220.0, .a = &def.abilities[1], .src = e, .variant = 1 } });
    } else if (frenzyActive(h) and h.rank[1] > 0) {
        g.emit(.{ .area = .{ .p = tp_hit, .dir = atk_dir, .radius = 275.0, .a = &def.abilities[1], .src = e, .variant = 2 } });
    }

    if (frenzyActive(h) and h.rank[1] > 0) {
        const u = g.w.get(e, .unit) orelse return;
        const st = g.w.get(e, .stats) orelse return;
        const tp = c.posOf(g, target);
        const r_idx = c.rankIdx(h.rank[1], 5);
        const mult = w_cleave_table[r_idx];
        var cleave_dmg = st.ad * mult;
        var flags: c.comp.DamageFlags = .{ .proc = true };
        if (st.crit > 0 and g.prng.random().float(f32) < st.crit) {
            cleave_dmg *= (1.75 + st.crit_dmg);
            flags.crit = true;
        }
        const splash = c.effect.queryCircle(g, e, u.team, tp, 275.0, .{ .exclude = target });
        for (splash.slice()) |dst| {
            g.hit(.{ .src = e, .dst = dst, .amount = cleave_dmg, .dtype = .physical, .flags = flags, .style = .buff_haste });
        }
    }
}

fn applyCrimsonCurse(g: *Game, src: Entity, dst: Entity, h: *const c.comp.Hero) void {
    const db = g.w.get(dst, .buffs) orelse return;
    const st = g.w.get(src, .stats) orelse return;
    const bonus_ad = @max(0.0, st.ad - baseAdAtLevel(h.level));
    const base_dmg = c.effect.levelLerp(h.level, 10.0, 54.71) + 0.50 * bonus_ad;

    for (&db.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.dur >= 1.0 and x.dur <= 5.0 and x.value > 0) {
            const stacks = @min(@as(f32, 5.0), x.dur + 1.0);
            const mult = 1.0 + 0.25 * (stacks - 1.0);
            x.dur = stacks;
            x.value = base_dmg * mult;
            x.time = 5.0;
            return;
        }
    }

    db.add(.{
        .kind = .stats,
        .value = base_dmg,
        .time = 5.0,
        .dur = 1.0,
        .stats = .{},
        .src = src,
    });
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (h.kit.dyn.u[3] == 1 and dealt > 0 and h.rank[1] > 0) {
        const heal_pct = w2_heal_pct[c.rankIdx(h.rank[1], 5)];
        _ = c.effect.healUnit(g, src, src, dealt * heal_pct);
    }
    if (!flags.proc and (flags.basic or flags.ability) and !tu.kind.structure()) {
        applyCrimsonCurse(g, src, dst, h);
    }
}

pub fn onKill(g: *Game, killer: Entity, _: *c.comp.Hero, victim: Entity, _: c.data.UnitKind) void {
    const db = g.w.get(victim, .buffs) orelse return;
    for (&db.list) |*x| {
        if (x.kind == .stats and x.src.eql(killer) and x.dur >= 1.0 and x.dur <= 5.0 and x.value > 0 and x.time > 0) {
            const rem_dmg = x.value * std.math.clamp(x.time / 5.0, 0.0, 1.0);
            x.* = .{};
            db.settle();
            _ = c.effect.healUnit(g, killer, killer, rem_dmg * 1.25);
            return;
        }
    }
}

fn releaseScream(g: *Game, e: Entity, h: *c.comp.Hero) void {
    if (h.kit.dyn.u[4] != 1) return;
    h.kit.dyn.u[4] = 0;
    g.fields.clearSlot(g, e, 2);

    const u = g.w.get(e, .unit) orelse return;
    const st = g.w.get(e, .stats) orelse return;
    const pos = c.posOf(g, e);
    var fq = g.w.query(&.{ .fx, .pos });
    while (fq.next()) |fr| {
        const fx = fr.get(.fx);
        if (fx.kind == .telegraph_rect and fx.team == u.team and fr.get(.pos).p.dist(pos) < 50.0) {
            g.w.kill(fr.e);
        }
    }
    const r_idx = c.rankIdx(h.rank[2], 5);
    const charge_frac = std.math.clamp((1.0 - h.kit.dyn.f[2]) / 1.0, 0.0, 1.0);
    h.kit.dyn.f[2] = 0;
    h.kit.dyn.f[3] = 0;

    const bonus_ad = @max(0.0, st.ad - baseAdAtLevel(h.level));
    const max_base = e_max_dmg[r_idx] + bonus_ad + st.ap;
    const scream_dmg = max_base * (0.35 + 0.65 * charge_frac);
    const range = 400.0 + 200.0 * charge_frac;
    const dir = c.dirTo(pos, h.kit.dyn.pt[0]);
    const full_charge = charge_frac >= 0.99;

    g.emit(.{ .area = .{ .p = pos, .dir = dir.angle(), .radius = range, .a = &def.abilities[2], .src = e, .variant = if (full_charge) @as(u8, 1) else 0 } });

    const targets = c.effect.queryRect(g, e, u.team, pos, dir.angle(), range, 190.0, .{});
    const wall_bonus = e_wall_dmg[r_idx] + 2.40 * bonus_ad + 2.40 * st.ap;
    for (targets.slice()) |dst| {
        g.hit(.{ .src = e, .dst = dst, .amount = scream_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
        _ = c.effect.applyCc(g, e, dst, .slow, 1.5, 0.80);

        if (full_charge) {
            const tp = c.posOf(g, dst);
            const push_dir = c.dirTo(pos, tp);
            var hit_wall = false;
            var wall_hit_p = tp.add(push_dir.mul(575.0));
            var dist_step: f32 = 25.0;
            while (dist_step <= 575.0) : (dist_step += 25.0) {
                const probe = tp.add(push_dir.mul(dist_step));
                if (!g.nav.walkable(probe)) {
                    hit_wall = true;
                    wall_hit_p = probe;
                    break;
                }
            }
            c.kits.displace(g, dst, pos, 575.0);
            if (hit_wall) {
                g.hit(.{ .src = e, .dst = dst, .amount = wall_bonus, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
                _ = c.effect.applyCc(g, e, dst, .knockup, 0.75, 0);
                _ = c.effect.applyCc(g, e, dst, .stun, 1.0, 0);
                g.emit(.{ .area = .{ .p = wall_hit_p, .dir = push_dir.angle(), .radius = 180.0, .a = &def.abilities[2], .src = e, .variant = 2 } });
            }
        }
    }
}

fn resolveHeadRush(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) void {
    const pos = c.posOf(g, e);
    if (target.isNone() or g.aliveUnit(target) == null) {
        const face = if (g.w.get(e, .pos)) |ps| ps.face else 0;
        g.emit(.{ .area = .{ .p = pos, .dir = face, .radius = 175.0, .a = &def.abilities[0], .src = e } });
        return;
    }
    const st = g.w.get(e, .stats) orelse return;
    const r_rank: u8 = @intFromFloat(@max(1.0, h.kit.dyn.f[1]));
    const r_idx = c.rankIdx(r_rank, 5);
    const bonus_ad = @max(0.0, st.ad - baseAdAtLevel(h.level));
    const q_ab = &def.abilities[0];
    const base_q = q_ab.dmg + q_ab.dmg_per * @as(f32, @floatFromInt(r_idx)) + q_ab.ap * st.ap;
    const q_dmg = base_q + 0.80 * bonus_ad;
    const tp = c.posOf(g, target);

    g.hit(.{ .src = e, .dst = target, .amount = q_dmg, .dtype = .physical, .flags = .{ .basic = true, .ability = true }, .style = .dash_strike });
    _ = c.effect.applyCc(g, e, target, .stun, 0.85, 0);

    // Armor & MR shred for 5s
    const shred = q_shred_table[r_idx];
    if (g.w.get(target, .stats)) |tst| {
        if (g.w.get(target, .buffs)) |tb| {
            tb.add(.{
                .kind = .stats,
                .stats = .{ .armor = -tst.armor * shred, .mr = -tst.mr * shred },
                .time = 5.0,
            });
        }
    }

    // If Q hits a non-hero during Blood Frenzy, shift target priority to non-heroes.
    if (g.w.get(target, .unit)) |tu| {
        if (tu.kind != .hero and frenzyActive(h)) {
            h.kit.dyn.u[1] = 1;
        }
    }

    if (g.w.get(e, .attack)) |at| {
        at.cd = 0;
        at.windup = 0;
    }

    g.emit(.{ .area = .{ .p = tp, .dir = c.dirTo(pos, tp).angle(), .radius = 175.0, .a = q_ab, .src = e } });
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q - Head Rush
            const target = findQTarget(g, e, ctx.cursor);
            if (target.isNone()) return;
            const tp = c.posOf(g, target);
            const dist = pos.dist(tp);
            const speed = 850.0 + 350.0 * std.math.clamp(dist / 475.0, 0.0, 1.0);
            h.kit.dyn.f[1] = @floatFromInt(ctx.spell.rank);
            const dashed = c.effect.dashUnit(g, e, .{
                .cursor = tp,
                .range = 475.0,
                .speed = speed,
                .wall_mode = .cross_if_landable,
                .arc_h = 1.65,
            });
            if (dashed) {
                h.kit.dyn.ent[1] = target;
                h.kit.dyn.u[6] = 1;
            } else {
                resolveHeadRush(g, e, h, target);
            }
        },
        1 => {
            // W - Blood Frenzy
            const dashed = c.effect.dashUnit(g, e, .{
                .cursor = ctx.cursor,
                .range = 300.0,
                .speed = 1100.0,
                .wall_mode = .cross_if_landable,
                .arc_h = 0.45,
            });
            const after_pos = c.posOf(g, e);
            if (!c.nearestEnemy(g, e, after_pos, 1000.0).isNone()) {
                h.kit.dyn.f[0] = 5.0;
                h.kit.dyn.u[0] = 1;
                h.kit.dyn.u[1] = 0;
                if (g.w.get(e, .attack)) |at| {
                    at.cd = 0;
                    at.windup = 0;
                }
            }
            if (dashed) {
                h.kit.dyn.u[7] = 1;
            } else {
                g.emit(.{ .area = .{ .p = after_pos, .dir = c.dirTo(pos, ctx.cursor).angle(), .radius = 300.0, .a = &def.abilities[1], .src = e, .variant = 0 } });
            }
        },
        2 => {
            // E - Chilling Scream (begin charge)
            h.kit.dyn.u[4] = 1;
            h.kit.dyn.f[2] = 1.0;
            h.kit.dyn.f[3] = 0.0;
            h.kit.dyn.pt[0] = ctx.cursor;
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            if (g.w.get(e, .order)) |o| o.* = .{};

            const dir = c.dirTo(pos, ctx.cursor);
            const end_p = pos.add(dir.mul(600.0));
            const team = c.teamOf(g, e);
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = 1.0,
                .radius = 600.0,
                .width = 190.0,
                .dir = dir.angle(),
                .to = end_p,
                .team = team,
                .color = style.vfx_pal.rose,
            });
            g.fields.clearSlot(g, e, 2);
            if (g.fields.allocSlot()) |fi| {
                g.fields.list[fi] = .{
                    .kind = .ground_zone,
                    .shape = .segment,
                    .owner = e,
                    .team = team,
                    .p = pos,
                    .p2 = end_p,
                    .half_width = 190.0,
                    .left = 1.0,
                    .dur = 1.0,
                    .dir = dir.angle(),
                    .charge_dur = 1.0,
                    .slot = 2,
                };
            }
        },
        3 => {
            // R - Certain Death (launch hemolith)
            const u = g.w.get(e, .unit) orelse return;
            const dir = c.dirTo(pos, ctx.cursor);
            const start = pos.add(dir.mul(u.radius));
            h.kit.dyn.pt[1] = start;
            h.kit.dyn.pt[2] = dir;
            h.kit.dyn.f[5] = 12000.0;
            h.kit.dyn.f[8] = @floatFromInt(ctx.spell.rank);
            h.kit.dyn.ent[2] = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = u.team,
                .start = start,
                .dir = dir,
                .speed = 2000.0,
                .range = 12000.0,
                .width = 160.0,
                .dmg = 0,
                .no_collide = true,
                .blockable = false,
                .reflectable = false,
                .ability = &def.abilities[3],
                .vfx_slot = 3,
                .color = style.vfx_pal.rose,
            });
        },
        else => {},
    }
}

fn findFrenzyTarget(g: *Game, e: Entity, pos: Vec2, team: u8, non_hero_first: bool) Entity {
    var best_hero: Entity = .none;
    var hero_d: f32 = std.math.floatMax(f32);
    var best_creep: Entity = .none;
    var creep_d: f32 = std.math.floatMax(f32);

    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.aimable(r.e, team) or c.kits.realmIsolated(g, e, r.e)) continue;
        const d = r.get(.pos).p.dist(pos) - u.radius;
        if (d > 1000.0) continue;
        if (u.kind == .hero) {
            if (d < hero_d) {
                hero_d = d;
                best_hero = r.e;
            }
        } else {
            if (d < creep_d) {
                creep_d = d;
                best_creep = r.e;
            }
        }
    }
    if (non_hero_first) {
        return if (!best_creep.isNone()) best_creep else best_hero;
    }
    return if (!best_hero.isNone()) best_hero else best_creep;
}

fn cleanseAllCc(b: *c.comp.Buffs) void {
    const cc_kinds = [_]c.comp.BuffKind{
        .slow, .root, .grounded, .silence, .disarm, .blind, .stun, .knockup, .fear, .charm, .taunt, .suppress, .polymorph,
    };
    for (cc_kinds) |k| b.remove(k);
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    // Clear per-tick Snack Attack heal latch (runs after damageSystem).
    h.kit.dyn.u[3] = 0;

    // Cache missing HP fraction & bonus HP for Crimson Curse healAmp.
    if (g.w.get(e, .health)) |hp| {
        if (g.w.get(e, .stats)) |st| {
            h.kit.dyn.f[6] = if (hp.max > 0) std.math.clamp(1.0 - hp.hp / hp.max, 0.0, 1.0) else 0.0;
            h.kit.dyn.f[7] = @max(0.0, st.hp - baseHpAtLevel(h.level));
        }
    }

    // Tick Crimson Curse bleeds on enemies.
    const my_st = g.w.get(e, .stats).?.*;
    const bonus_ad = @max(0.0, my_st.ad - baseAdAtLevel(h.level));
    const base_heal = c.effect.levelLerp(h.level, 2.0, 13.68) + 0.12 * bonus_ad;
    const extra_heal = c.effect.levelLerp(h.level, 0.63, 3.42) + 0.03125 * bonus_ad;

    var bq = g.w.query(&.{ .unit, .health, .buffs });
    while (bq.next()) |r| {
        const tu = r.get(.unit);
        if (!tu.alive) continue;
        const tb = r.get(.buffs);
        for (tb.list) |x| {
            if (x.kind == .stats and x.src.eql(e) and x.dur >= 1.0 and x.dur <= 5.0 and x.value > 0 and x.time > 0) {
                const dps = x.value / 5.0;
                g.hit(.{ .src = e, .dst = r.e, .amount = dps * c.dt, .dtype = .physical, .flags = .{ .proc = true } });
                const total_heal = base_heal + extra_heal * (x.dur - 1.0);
                _ = c.effect.healUnit(g, e, e, (total_heal / 5.0) * c.dt);
                break;
            }
        }
    }

    const u = g.w.get(e, .unit) orelse return;
    const pos_comp = g.w.get(e, .pos) orelse return;

    // Emit R windup telegraph once when cast begins.
    if (h.cast.slot == 3) {
        if (h.kit.dyn.f[9] <= 0) {
            h.kit.dyn.f[9] = 1.0;
            const r_dir = c.dirTo(pos_comp.p, h.cast.at);
            const r_end = pos_comp.p.add(r_dir.mul(2400.0));
            g.fx(pos_comp.p, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = 2400.0,
                .width = 160.0,
                .dir = r_dir.angle(),
                .to = r_end,
                .team = u.team,
                .color = style.vfx_pal.rose,
            });
            g.fx(pos_comp.p, .{
                .kind = .telegraph_laser,
                .dur = h.cast.t + c.dt,
                .radius = 2400.0,
                .width = 6.0,
                .dir = r_dir.angle(),
                .to = r_end,
                .team = u.team,
                .color = style.vfx_pal.rose,
                .up = 0.95,
            });
        }
    } else {
        h.kit.dyn.f[9] = 0;
    }

    // Resolve Q dash impact on landing.
    if (h.kit.dyn.u[6] == 1) {
        const dash_done = if (g.w.get(e, .mover)) |m| m.dash_t <= 0 else true;
        if (dash_done) {
            h.kit.dyn.u[6] = 0;
            const qtgt = h.kit.dyn.ent[1];
            h.kit.dyn.ent[1] = .none;
            resolveHeadRush(g, e, h, qtgt);
        }
    }

    // Emit W1 landing wide blood shockwave when initial dash finishes.
    if (h.kit.dyn.u[7] == 1) {
        const dash_done = if (g.w.get(e, .mover)) |m| m.dash_t <= 0 else true;
        if (dash_done) {
            h.kit.dyn.u[7] = 0;
            g.emit(.{ .area = .{ .p = pos_comp.p, .dir = pos_comp.face, .radius = 300.0, .a = &def.abilities[1], .src = e, .variant = 0 } });
        }
    }

    // Tick R hemolith flight.
    if (h.kit.dyn.f[5] > 0) {
        const from = h.kit.dyn.pt[1];
        const step = @min(h.kit.dyn.f[5], 2000.0 * c.dt);
        const to = from.add(h.kit.dyn.pt[2].mul(step));
        h.kit.dyn.pt[1] = to;
        h.kit.dyn.f[5] -= step;

        var hit_prey: Entity = .none;
        var best_d: f32 = std.math.floatMax(f32);
        for (g.heroes[1 - u.team]) |fe| {
            if (!g.targetable(fe, u.team) or c.kits.realmIsolated(g, e, fe)) continue;
            const fu = g.w.get(fe, .unit) orelse continue;
            const fp = c.posOf(g, fe);
            if (Vec2.segDist(fp, from, to) <= 160.0 + fu.radius) {
                const d = fp.dist(from);
                if (d < best_d) {
                    best_d = d;
                    hit_prey = fe;
                }
            }
        }
        if (!hit_prey.isNone()) {
            h.kit.dyn.f[5] = 0;
            if (!h.kit.dyn.ent[2].isNone()) {
                g.w.kill(h.kit.dyn.ent[2]);
                h.kit.dyn.ent[2] = .none;
            }
            h.kit.dyn.ent[0] = hit_prey;
            h.kit.dyn.u[5] = 1;
            if (g.w.get(hit_prey, .hero)) |vh| vh.recall = 0;
            if (g.w.get(hit_prey, .unit)) |vu| vu.reveal = 6.0;
            if (g.w.get(e, .buffs)) |b| cleanseAllCc(b);
            if (g.w.get(e, .mover)) |m| c.movement.stop(m);
            if (g.w.get(e, .order)) |o| o.* = .{};
            g.emit(.{ .area = .{ .p = c.posOf(g, hit_prey), .dir = h.kit.dyn.pt[2].angle(), .radius = 320.0, .a = &def.abilities[3], .src = e, .variant = 1 } });
        } else if (h.kit.dyn.f[5] <= 0 and !h.kit.dyn.ent[2].isNone()) {
            g.w.kill(h.kit.dyn.ent[2]);
            h.kit.dyn.ent[2] = .none;
        }
    }

    // Tick R unstoppable dash to marked prey.
    if (h.kit.dyn.u[5] == 1) {
        const prey = h.kit.dyn.ent[0];
        if (g.aliveUnit(prey) == null) {
            h.kit.dyn.u[5] = 0;
            h.kit.dyn.ent[0] = .none;
        } else {
            const tp = c.posOf(g, prey);
            const delta = tp.sub(pos_comp.p);
            const dist = delta.len();
            const fly_step = 2800.0 * c.dt;
            if (dist <= @max(80.0, fly_step)) {
                pos_comp.p = g.nav.snap(tp);
                pos_comp.face = delta.angle();
                h.kit.dyn.u[5] = 0;

                const r_rank: u8 = @intFromFloat(@max(1.0, h.kit.dyn.f[8]));
                const r_idx = c.rankIdx(r_rank, 3);
                const exp_dmg = r_exp_dmg[r_idx] + 1.30 * my_st.ap;
                g.emit(.{ .area = .{ .p = pos_comp.p, .dir = pos_comp.face, .radius = 575.0, .a = &def.abilities[3], .src = e, .variant = 0 } });
                const blast = c.effect.queryCircle(g, e, u.team, pos_comp.p, 575.0, .{});
                for (blast.slice()) |dst| {
                    g.hit(.{ .src = e, .dst = dst, .amount = exp_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_burst });
                    if (!dst.eql(prey)) {
                        _ = c.effect.applyCc(g, e, dst, .fear, 1.0, 0);
                        _ = c.effect.applyCc(g, e, dst, .slow, 1.0, 0.35);
                    }
                }
                h.kit.dyn.f[4] = 12.0;
                h.kit.dyn.f[0] = 0;
                if (h.rank[1] > 0) h.kit.dyn.u[0] = 1;
                if (g.w.get(e, .attack)) |at| {
                    at.cd = 0;
                    at.windup = 0;
                }
            } else {
                pos_comp.p = pos_comp.p.add(delta.norm().mul(fly_step));
                pos_comp.face = delta.angle();
                if (g.w.get(e, .mover)) |m| c.movement.stop(m);
                if (g.w.get(e, .order)) |o| o.* = .{};
            }
        }
    }

    // Tick E (Chilling Scream) charge.
    if (h.kit.dyn.u[4] == 1) {
        if (g.w.get(e, .mover)) |m| c.movement.stop(m);
        if (g.w.get(e, .order)) |o| o.* = .{};
        if (g.w.get(e, .attack)) |at| at.windup = 0;

        h.kit.dyn.f[2] -= c.dt;
        h.kit.dyn.f[3] += c.dt;
        if (h.kit.dyn.f[3] >= 0.25) {
            h.kit.dyn.f[3] -= 0.25;
            if (g.w.get(e, .health)) |hp| {
                const heal_pct = e_heal_pct[c.rankIdx(h.rank[2], 5)];
                _ = c.effect.healUnit(g, e, e, hp.max * heal_pct);
            }
        }
        if (h.kit.dyn.f[2] <= 0) {
            h.kit.dyn.f[2] = 0;
            releaseScream(g, e, h);
        }
    }

    // Tick Blood Frenzy / Hematomania forced targeting.
    if (h.kit.dyn.f[0] > 0) {
        h.kit.dyn.f[0] = @max(0.0, h.kit.dyn.f[0] - c.dt);
        if (h.kit.dyn.f[0] <= 0) {
            h.kit.dyn.u[0] = 0;
            h.kit.dyn.u[1] = 0;
        }
    }
    if (h.kit.dyn.f[4] > 0) {
        h.kit.dyn.f[4] = @max(0.0, h.kit.dyn.f[4] - c.dt);
        if (g.aliveUnit(h.kit.dyn.ent[0]) == null) {
            h.kit.dyn.f[4] = 0;
            h.kit.dyn.ent[0] = .none;
        }
    }

    if (frenzyActive(h) and h.kit.dyn.u[5] == 0) {
        const m_active = if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false;
        const tgt = if (h.kit.dyn.f[4] > 0 and g.aimable(h.kit.dyn.ent[0], u.team))
            h.kit.dyn.ent[0]
        else
            findFrenzyTarget(g, e, pos_comp.p, u.team, h.kit.dyn.u[1] == 1);

        if (tgt.isNone()) {
            if (!m_active and h.kit.dyn.f[0] > 0) {
                h.kit.dyn.f[0] = 0;
                h.kit.dyn.u[0] = 0;
                h.kit.dyn.u[1] = 0;
            }
        } else {
            if (g.w.get(e, .order)) |o| {
                o.* = .{ .kind = .attack, .target = tgt };
            }
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const tp = ctx.tp;
    const dist = ctx.dist;
    const ehp = ctx.ehp;
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (ctx.slot) {
        0 => if (dist <= ctx.a.range and canCast(g, e, h, 0, tp)) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp } });
            return true;
        },
        1 => if (frenzyActive(h)) {
            if (h.kit.dyn.u[0] == 1 and dist <= ctx.st.range + 140 and ehp.hp < ehp.max * 0.85) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
                return true;
            }
        } else if (dist <= 550) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
            return true;
        },
        2 => if (h.kit.dyn.u[4] == 1) {
            if (h.kit.dyn.f[2] <= 0.1 or dist > 550) {
                g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
                return true;
            }
        } else if (my_hp.hp < my_hp.max * 0.55 and dist <= 500) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => if (dist > 400 and dist <= 2500 and ehp.hp < ehp.max * 0.85) {
            g.command(e, .{ .cast = .{ .slot = 3, .at = tp.add(ctx.vel.mul(0.25)) } });
            return true;
        },
        else => {},
    }
    return false;
}

test "briar passive bleed stacks, heals on bleed death, and amplifies healing by missing HP" {
    const g = try c.testDuel(.briar);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6480, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    // Missing HP increases healAmp
    const base_amp = healAmp(h);
    g.w.get(p, .health).?.hp = g.w.get(p, .health).?.max * 0.3;
    c.runSim(g, 0.05);
    try std.testing.expect(healAmp(h) > base_amp + 0.2);

    // Basic attacks apply Crimson Curse bleed and tick damage over time
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.45);
    g.command(p, .stop);
    const hp_after_hit = g.w.get(foe, .health).?.hp;
    c.runSim(g, 0.5);
    try std.testing.expect(g.w.get(foe, .health).?.hp < hp_after_hit);

    // Killing a bleeding target heals 125% of remaining bleed damage
    const php0 = g.w.get(p, .health).?.hp;
    g.w.get(foe, .health).?.hp = 5;
    g.hit(.{ .src = p, .dst = foe, .amount = 100, .dtype = .true_damage });
    c.runSim(g, 0.05);
    try std.testing.expect(g.w.get(p, .health).?.hp > php0);
}

test "briar Q stuns, shreds armor/mr, and resets attack timer" {
    const g = try c.testDuel(.briar);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const armor0 = g.w.get(foe, .stats).?.armor;
    const mr0 = g.w.get(foe, .stats).?.mr;
    const hp0 = g.w.get(p, .health).?.hp;

    // Trigger an auto at melee range first, then test Q reset
    g.teleport(foe, .{ .x = 6480, .y = 7000 });
    g.tick();
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.4);
    g.command(p, .stop);

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6480, .y = 7000 } } });
    try std.testing.expect(g.w.get(p, .mover).?.dash_arc_h > 1.0);
    c.runSim(g, 0.2);
    try std.testing.expect(g.w.get(p, .health).?.hp < hp0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expect(g.w.get(foe, .stats).?.armor < armor0);
    try std.testing.expect(g.w.get(foe, .stats).?.mr < mr0);
    try std.testing.expect(g.w.get(p, .attack).?.cd <= 0);
    var saw_q_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.src.eql(p) and ev.area.a.style == .dash_strike) saw_q_area = true;
    }
    try std.testing.expect(saw_q_area);
}

test "briar W enters Blood Frenzy, blocks manual moves, and recasts W2 Snack Attack" {
    const g = try c.testDuel(.briar);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    const base_ms = g.w.get(p, .stats).?.ms;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.25);

    try std.testing.expect(h.kit.dyn.f[0] > 0);
    try std.testing.expect(ghost(h));
    try std.testing.expect(g.w.get(p, .stats).?.ms > base_ms * 1.3);
    try std.testing.expect(onMoveOrder(g, p, .{ .x = 6000, .y = 7000 }));

    // Cast W2 (Snack Attack) and let Briar bite foe for heal
    g.w.get(p, .health).?.hp -= 600;
    const hp_before = g.w.get(p, .health).?.hp;
    const heal_before = h.healing_done;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6550, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expect(h.kit.dyn.u[0] == 0);
    try std.testing.expect(g.w.get(p, .health).?.hp > hp_before);
    try std.testing.expect(h.healing_done > heal_before);
    var saw_w1_area = false;
    var saw_w2_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.src.eql(p) and ev.area.a.style == .buff_haste) {
            if (ev.area.variant == 0) saw_w1_area = true;
            if (ev.area.variant == 1) saw_w2_area = true;
        }
    }
    try std.testing.expect(saw_w1_area);
    try std.testing.expect(saw_w2_area);
}

test "briar E terminates Frenzy, heals during charge, and slams enemies into walls" {
    const g = try c.testDuel(.briar);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 6550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    // Spawn terrain wall behind foe so full-charge E slams foe into it
    _ = g.fields.spawnTerrainWall(g, p, 0, .{ .x = 6750, .y = 7000 }, 80.0, 5.0);
    g.tick();

    const h = g.w.get(p, .hero).?;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6480, .y = 7000 } } });
    c.runSim(g, 0.2);
    try std.testing.expect(h.kit.dyn.f[0] > 0);
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();

    // Cast E: cancels Blood Frenzy, gains 35% DR, heals over 1s, then slams foe into wall
    g.w.get(p, .health).?.hp -= 500;
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    const heal0 = h.healing_done;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expectEqual(@as(f32, 0), h.kit.dyn.f[0]);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[4]);
    try std.testing.expectEqual(@as(f32, 0.65), damageMult(g, p, h, .physical));
    var saw_e_rect = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect) saw_e_rect = true;
    }
    try std.testing.expect(saw_e_rect);

    c.runSim(g, 1.0);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[4]);
    try std.testing.expect(h.healing_done > heal0);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0 - 150.0);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    var saw_e_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.src.eql(p) and ev.area.a.style == .zone_magic) saw_e_area = true;
    }
    try std.testing.expect(saw_e_area);
}

test "briar R launches hemolith, cleanses CC, flies unstoppable, fears nearby, enters Hematomania" {
    const g = try c.testDuel(.briar);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    const foe2 = g.heroes[1][1];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    while (g.w.get(foe2, .hero).?.level < 18) g.giveXp(foe2, 1000);
    g.teleport(p, .{ .x = 6400, .y = 7000 });
    g.teleport(foe, .{ .x = 7400, .y = 7000 });
    g.teleport(foe2, .{ .x = 7550, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(p, .hero).?;
    const foe2_hp0 = g.w.get(foe2, .health).?.hp;
    const armor0 = g.w.get(p, .stats).?.armor;

    // Cast R toward foe (1.25s windup + 0.25s recover)
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7400, .y = 7000 } } });
    c.runSim(g, 0.15);
    var saw_r_rect = false;
    var saw_r_laser = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_rect) saw_r_rect = true;
        if (fr.get(.fx).kind == .telegraph_laser) saw_r_laser = true;
    }
    try std.testing.expect(saw_r_rect);
    try std.testing.expect(saw_r_laser);

    c.runSim(g, 1.20);
    var saw_r_proj = false;
    var pq_r = g.w.query(&.{.proj});
    while (pq_r.next()) |pr| {
        if (pr.get(.proj).src.eql(p) and pr.get(.proj).vfx_slot == 3) saw_r_proj = true;
    }
    try std.testing.expect(saw_r_proj);

    // Hemolith should be flying; apply a slow to Briar just before hit to verify cleanse
    _ = c.effect.applyCc(g, foe, p, .slow, 3.0, 0.50);
    c.runSim(g, 0.9);

    try std.testing.expect(!g.w.get(p, .buffs).?.has(.slow));
    try std.testing.expect(h.kit.dyn.f[4] > 0);
    try std.testing.expect(g.w.get(p, .stats).?.armor > armor0);
    try std.testing.expect(g.w.get(foe2, .health).?.hp < foe2_hp0);
    try std.testing.expect(g.w.get(foe2, .buffs).?.has(.fear));
    var saw_r_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.src.eql(p) and ev.area.a.style == .ult_burst and ev.area.variant == 0) saw_r_area = true;
    }
    try std.testing.expect(saw_r_area);
}
