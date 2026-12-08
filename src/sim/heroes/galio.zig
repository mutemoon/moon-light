//! Galio (加里奥) — The Colossus, anti-magic warden with AoE passive smash, converging winds, taunt shield, knockup punch, and global entrance.
const c = @import("common.zig");
const std = c.std;

const passive_cd: f32 = 5.0;
const passive_radius: f32 = 250.0;
const passive_cdr_per_cast: f32 = 3.0;

const q_flank_offset: f32 = 95.0;
const q_curve: f32 = 225.0;
const q_tornado_dur: f32 = 2.0;
const q_tornado_tick: f32 = 0.5;
const q_tornado_move_speed: f32 = 100.0;
const q_monster_tick_cap: f32 = 150.0;

const w_max_channel: f32 = 2.0;
const w_ramp_time: f32 = 1.25;
const w_post_dr_dur: f32 = 2.0;
const w_self_slow: f32 = 0.15;
const w_min_radius: f32 = 175.0;
const w_max_radius: f32 = 350.0;

const e_backstep_dist: f32 = 180.0;
const e_backstep_speed: f32 = 480.0;
const e_hit_radius: f32 = 180.0;
const e_knockup_dur: f32 = 0.75;

const r_channel_dur: f32 = 2.75;
const r_leap_delay: f32 = 0.85;
const r_leap_arc_h: f32 = 5.5;
const r_shield_dur: f32 = 5.0;
const r_taunt_dur: f32 = 0.75;
const r_push_dist: f32 = 180.0;

const q_tornado_tag: u8 = 1;

pub const def: c.data.HeroDef = .{
    .name = "加里奥",
    .title = "巨神",
    .role = "守护者",
    .lore = "以禁魔石雕铸的巨像守卫，凭双翼护佑友军、以战风与嘲讽镇压法师。",
    .passive = .{ "巨石碾击", "周期性强化下次普攻，获得40%攻速并对目标周围造成基于等级、攻击、法强与额外魔抗的范围魔法伤害（AD部分可暴击）；技能命中英雄或史诗野怪减少3秒冷却" },
    .base = .{
        .hp = 600,
        .mp = 410,
        .hp_regen = 1.6,
        .mp_regen = 1.9,
        .ad = 59,
        .armor = 24,
        .mr = 32,
        .attack_speed = 0.625,
        .ms = 340,
        .range = 150,
    },
    .per = .{
        .hp = 130.89,
        .mp = 41.4,
        .hp_regen = 0.168,
        .mp_regen = 0.146,
        .ad = 3.61,
        .armor = 4.89,
        .mr = 2.13,
    },
    .projectile_speed = 0,
    .visual_base = .warden,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .merc_treads, .riftmaker, .zhonyas, .rabadons, .jaksho, .spirit_visage },
    .abilities = .{
        .{
            .name = "战争之风",
            .desc = "向两侧发出两股交汇风爆造成70-210(+70%法强)魔法伤害，并在交汇处生成持续2秒的移动龙卷风，每0.5秒造成目标最大生命百分比魔法伤害",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 11,
            .cd_per = 1,
            .mana = 70,
            .dmg = 70,
            .dmg_per = 35,
            .ap = 0.70,
            .dtype = .magic,
            .range = 825,
            .radius = 150,
            .speed = 1400,
            .windup = 0.25,
            .recover = 0.10,
        },
        .{
            .name = "杜朗石像",
            .desc = "被动：脱战12/10/8秒获7.5%-13.5%最大生命护盾。主动：引导最多2秒获得双抗减伤并减速自身15%，再次释放或结束时嘲讽周围0.5-1.5秒并造成伤害",
            .kind = .special,
            .style = .buff_shield,
            .cd = 18,
            .cd_per = 1,
            .mana = 50,
            .dmg = 20,
            .dmg_per = 10,
            .ap = 0.30,
            .dtype = .magic,
            .range = 350,
            .radius = 350,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "正义之拳",
            .desc = "后撤一步后向前冲刺直到命中敌方英雄或地形，对穿过敌人造成90-250(+90%法强)魔法伤害（对非英雄减少80%）并击飞与暴露0.75秒",
            .kind = .special,
            .style = .dash_strike,
            .cd = 11,
            .cd_per = 1,
            .mana = 50,
            .dmg = 90,
            .dmg_per = 40,
            .ap = 0.90,
            .dtype = .magic,
            .range = 650,
            .radius = 200,
            .speed = 2300,
            .windup = 0,
            .recover = 0.10,
        },
        .{
            .name = "英雄登场",
            .desc = "选定友军位置为落点，重置杜朗石像护盾并为区域内友军提供5秒护盾；2.75秒引导后着陆造成150/250/350(+70%法强)魔法伤害、击退并嘲讽0.75秒",
            .kind = .special,
            .style = .ult_control,
            .cd = 180,
            .cd_per = 20,
            .mana = 100,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 0.70,
            .dtype = .magic,
            .range = 4000,
            .radius = 650,
            .windup = 0,
            .recover = 0.15,
        },
    },
};

fn bonusMr(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base_mr = def.base.mr + def.per.mr * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.mr - base_mr);
}

fn bonusHp(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const base_hp = def.base.hp + def.per.hp * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.hp - base_hp);
}

fn wPassiveRecharge(level: u8) f32 {
    if (level >= 11) return 8.0;
    if (level >= 6) return 10.0;
    return 12.0;
}

fn wPassiveShieldAmount(h: *const c.comp.Hero, max_hp: f32) f32 {
    if (h.rank[1] == 0) return 0;
    const pct = 0.075 + 0.015 * @as(f32, @floatFromInt(c.rankIdx(h.rank[1], 5)));
    return max_hp * pct;
}

fn rRange(rank: u8) f32 {
    return 4000.0 + 750.0 * @as(f32, @floatFromInt(c.rankIdx(rank, 3)));
}

fn refreshWPassiveShield(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    if (h.rank[1] == 0) return;
    const hp = g.w.get(e, .health) orelse return;
    const target_shield = wPassiveShieldAmount(h, hp.max);
    const delta = target_shield - hp.shield;
    if (delta > 1.0) {
        c.effect.shieldUnit(g, e, delta, 120.0);
        h.spell.alt_cd_max[2] = hp.shield;
    }
}

fn findTargetAlly(g: *c.Game, src: c.Entity, cursor: ?c.Vec2, max_range: f32) c.Entity {
    const my_team = c.teamOf(g, src);
    const my_pos = c.posOf(g, src);
    var best: c.Entity = .none;
    var best_score: f32 = std.math.floatMax(f32);
    for (g.heroes[my_team]) |ally| {
        if (ally.eql(src) or g.aliveUnit(ally) == null) continue;
        const ap = c.posOf(g, ally);
        if (ap.dist(my_pos) > max_range) continue;
        const score = if (cursor) |cur| ap.dist(cur) else ap.dist(my_pos);
        if (score < best_score) {
            best_score = score;
            best = ally;
        }
    }
    return best;
}

fn pushAwayNoWall(g: *c.Game, dst: c.Entity, origin: c.Vec2, amount: f32) void {
    const u = g.aliveUnit(dst) orelse return;
    if (u.kind.structure()) return;
    if (g.w.get(dst, .buffs)) |b| if (b.has(.unstoppable) or b.has(.stasis)) return;
    const m = g.w.get(dst, .mover) orelse return;
    const pos = g.w.get(dst, .pos) orelse return;

    const d = pos.p.sub(origin);
    const dir = if (d.len() < 5.0) c.Vec2.init(1, 0) else d.norm();
    var step: f32 = 0;
    while (step < amount) {
        const next = @min(amount, step + 20.0);
        if (!g.nav.walkable(pos.p.add(dir.mul(next)))) break;
        step = next;
    }
    if (step > 20.0) {
        const to = c.kits.clampPos(g, dst, pos.p.add(dir.mul(step)));
        c.movement.dashTo(m, pos.p, to, 1500.0, 254);
    }
}

fn releaseW(g: *c.Game, e: c.Entity, h: *c.comp.Hero, rem_t: f32) void {
    if (h.kit.dyn.u[0] == 0) return;
    h.kit.dyn.u[0] = 0;
    h.kit.dyn.u[1] = 1;
    h.kit.dyn.channel = .{};
    h.spell.alt_cd[2] = w_post_dr_dur;
    g.fields.clearSlot(g, e, 1);
    if (g.w.get(e, .buffs)) |b| b.remove(.slow);

    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const elapsed = std.math.clamp(w_max_channel - rem_t, 0.0, w_max_channel);
    const frac = std.math.clamp(elapsed / w_ramp_time, 0.0, 1.0);
    const radius = w_min_radius + (w_max_radius - w_min_radius) * frac;
    const rank = @max(1, h.rank[1]);
    const w_def = &def.abilities[1];
    const base_dmg = w_def.damage(rank, st);
    const dmg = base_dmg * (1.0 + 2.0 * frac);
    const taunt_dur = 0.5 + 1.0 * frac;

    h.kit.dyn.u[2] = 1;
    const p = c.posOf(g, e);
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), p, radius, .{});
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        if (dmg > 0) {
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = w_def.style });
        }
        const du = g.w.get(dst, .unit) orelse continue;
        if (du.kind == .hero) {
            _ = c.effect.applyCc(g, e, dst, .taunt, taunt_dur, 0);
            _ = c.effect.applyCc(g, e, dst, .slow, taunt_dur + 0.5, 0.75);
        }
    }
    g.emit(.{ .area = .{ .p = p, .dir = 0, .radius = radius, .a = w_def, .src = e } });

    const cd = w_def.cooldown(rank, st);
    h.cd[1] = cd;
    h.cd_max[1] = cd;
}

fn beginForwardDash(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const p = c.posOf(g, e);
    const fwd = c.Vec2.fromAngle(h.spell.alt_cd_max[0]);
    h.kit.dyn.u[4] = 2;
    const target = p.add(fwd.mul(def.abilities[2].range));
    if (!c.effect.dashUnit(g, e, .{
        .cursor = target,
        .range = def.abilities[2].range,
        .speed = def.abilities[2].speed,
        .wall_mode = .stop_at_wall,
    })) {
        h.kit.dyn.u[4] = 0;
    }
}

fn sweepJusticePunch(g: *c.Game, e: c.Entity, h: *c.comp.Hero) bool {
    const p = c.posOf(g, e);
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const rank = @max(1, h.kit.dyn.u[5]);
    const e_def = &def.abilities[2];
    const full_dmg = e_def.damage(rank, st);
    const hits = c.effect.queryCircle(g, e, c.teamOf(g, e), p, e_hit_radius, .{});
    var hit_hero = false;
    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        const du = g.w.get(dst, .unit) orelse continue;
        if (g.w.get(dst, .buffs)) |b| {
            var already_hit = false;
            for (b.list) |x| {
                if (x.kind == .knockup and x.src.eql(e) and x.time > 0.45) {
                    already_hit = true;
                    break;
                }
            }
            if (already_hit) continue;
        }
        const dmg = if (du.kind == .hero) full_dmg else full_dmg * 0.20;
        g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = e_def.style });
        _ = c.effect.applyCc(g, e, dst, .knockup, e_knockup_dur, 0);
        du.reveal = @max(du.reveal, e_knockup_dur);
        if (du.kind == .hero) {
            hit_hero = true;
            break;
        }
    }
    return hit_hero;
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    if (slot == 0) {
        return 70.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(h.rank[0], 5)));
    }
    if (slot == 1 and h.kit.dyn.u[0] == 1) return 0;
    const sp = c.spellbook.resolveSlot(h, slot);
    return c.spellbook.effectiveManaCost(sp);
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.spell.alt_cd[0] <= 0) {
        s.as_pct += 0.40;
    }
}

pub fn empoweredAttack(_: *const c.Game, _: c.Entity, h: *const c.comp.Hero) bool {
    return h.spell.alt_cd[0] <= 0;
}

pub fn modifyBasicAttack(g: *c.Game, e: c.Entity, h: *c.comp.Hero, _: c.Entity) c.kit_api.BasicAttackMod {
    if (h.spell.alt_cd[0] > 0) return .{};
    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const base_p = c.effect.levelLerp(h.level, 15.0, 126.76);
    const magic_part = base_p + 0.40 * st.ap + 0.60 * bonusMr(h, st);
    return .{
        .magic_bonus = magic_part,
        .crit_mult = 0.55, // AD portion crit reaches 2.30x total when critting
        .hit_style = .sunder,
    };
}

pub fn onBasicAttack(g: *c.Game, e: c.Entity, target: c.Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.spell.alt_cd[0] > 0) return;
    h.spell.alt_cd[0] = passive_cd;

    const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
    const tp = c.posOf(g, target);
    const base_p = c.effect.levelLerp(h.level, 15.0, 126.76);
    const ad_mult: f32 = if (st.crit > 0 and g.prng.random().float(f32) < st.crit) (2.30 + st.crit_dmg) else 1.0;
    const aoe_dmg = base_p + ad_mult * st.ad + 0.40 * st.ap + 0.60 * bonusMr(h, st);
    const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), tp, passive_radius, .{ .exclude = target });
    for (targets.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{ .src = e, .dst = dst, .amount = aoe_dmg, .dtype = .magic, .flags = .{ .proc = true }, .style = .sunder });
    }
    g.fx(tp, .{ .kind = .ring, .dur = 0.25, .radius = passive_radius, .color = def.abilities[0].color });
}

pub fn onAbilityCast(_: *c.Game, _: c.Entity, h: *c.comp.Hero, slot: u8) void {
    if (slot != 1) h.kit.dyn.u[2] = 1;
}

pub fn onDamageDealt(_: *c.Game, _: c.Entity, _: c.Entity, h: *c.comp.Hero, tu: *const c.comp.Unit, dealt: f32, flags: c.comp.DamageFlags) void {
    if (!flags.ability or flags.proc or dealt <= 0) return;
    if (h.kit.dyn.u[2] == 0) return;
    if (tu.kind == .hero or tu.kind == .dragon or tu.kind == .baron) {
        h.kit.dyn.u[2] = 0;
        h.spell.alt_cd[0] = @max(0.0, h.spell.alt_cd[0] - passive_cdr_per_cast);
    }
}

pub fn onHurt(_: *c.Game, _: c.Entity, h: *c.comp.Hero, _: f32, dealt: f32, _: c.data.DamageType) void {
    if (dealt > 0) h.spell.alt_cd[1] = wPassiveRecharge(h.level);
}

pub fn damageMult(g: *const c.Game, dst: c.Entity, h: *const c.comp.Hero, dtype: c.data.DamageType) f32 {
    if (h.kit.dyn.u[0] == 0 and h.spell.alt_cd[2] <= 0) return 1.0;
    if (dtype == .true_damage) return 1.0;
    const st = if (g.w.get(dst, .stats)) |s| s.* else def.base;
    const r = @as(f32, @floatFromInt(c.rankIdx(@max(1, h.rank[1]), 5)));
    const bmr = bonusMr(h, st);
    const bhp = bonusHp(h, st);
    return switch (dtype) {
        .physical => blk: {
            const dr = (0.125 + 0.025 * r) + 0.01 * (st.ap / 100.0) + 0.04 * (bmr / 100.0);
            break :blk @max(0.10, 1.0 - @min(0.85, dr));
        },
        .magic => blk: {
            const dr = (0.25 + 0.05 * r) + 0.04 * (st.ap / 100.0) + 0.08 * (bmr / 100.0) + 0.01 * (bhp / 100.0);
            break :blk @max(0.10, 1.0 - @min(0.90, dr));
        },
        .true_damage => 1.0,
    };
}

pub fn canCast(g: *c.Game, e: c.Entity, h: *const c.comp.Hero, slot: u8, _: ?c.Vec2) bool {
    if (h.kit.dyn.u[0] == 1) return slot == 1;
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 3) return false;
    if (slot == 3) {
        return !findTargetAlly(g, e, null, rRange(h.rank[3])).isNone();
    }
    return true;
}

pub fn intercept(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, _: c.Vec2) bool {
    if (slot == 1 and h.kit.dyn.u[0] == 1) {
        releaseW(g, e, h, h.kit.dyn.channel.t);
        return true;
    }
    return false;
}

pub fn onChannelEnd(g: *c.Game, e: c.Entity, h: *c.comp.Hero, slot: u8, cursor: c.Vec2, _: c.Entity) void {
    if (slot == 1) {
        releaseW(g, e, h, 0.0);
        return;
    }
    if (slot == 3) {
        h.kit.dyn.u[3] = 0;
        g.fields.clearSlot(g, e, 3);
        const land_p = c.kits.clampPos(g, e, g.nav.snap(cursor));
        if (g.w.get(e, .mover)) |m| {
            m.dash_t = 0;
            m.dash_dur = 0;
            m.dash_arc_h = 0;
            m.dash_surf_y = 0;
            m.dash_slot = 255;
            c.movement.stop(m);
        }
        if (g.w.get(e, .pos)) |pos| {
            pos.p = land_p;
            pos.prev = land_p;
        }
        if (g.w.get(e, .order)) |o| o.* = .{};

        const st = if (g.w.get(e, .stats)) |s| s.* else def.base;
        const r_def = &def.abilities[3];
        const rank = @max(1, h.rank[3]);
        const dmg = r_def.damage(rank, st);
        h.kit.dyn.u[2] = 1;
        const targets = c.effect.queryCircle(g, e, c.teamOf(g, e), land_p, r_def.radius, .{});
        for (targets.slice()) |dst| {
            if (c.kits.realmIsolated(g, e, dst)) continue;
            g.hit(.{ .src = e, .dst = dst, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = r_def.style });
            pushAwayNoWall(g, dst, land_p, r_push_dist);
            _ = c.effect.applyCc(g, e, dst, .knockup, r_taunt_dur, 0);
            _ = c.effect.applyCc(g, e, dst, .taunt, r_taunt_dur, 0);
        }
        g.emit(.{ .area = .{ .p = land_p, .dir = 0, .radius = r_def.radius, .a = r_def, .src = e } });
    }
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const p = c.posOf(g, e);
    const team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            // Q - Winds of War: two converging curved windblasts + 2s moving tornado
            const dir = c.dirTo(p, ctx.cursor);
            const perp = c.Vec2.init(-dir.y, dir.x);
            const dist = std.math.clamp(ctx.cursor.sub(p).len(), 120.0, ctx.spell.def.range);
            const target = p.add(dir.mul(dist));

            const start_l = p.add(perp.mul(q_flank_offset));
            const start_r = p.sub(perp.mul(q_flank_offset));
            const dir_l = c.dirTo(start_l, target);
            const dir_r = c.dirTo(start_r, target);
            const path_len = start_l.dist(target);
            const speed = ctx.spell.def.speed;

            h.kit.dyn.u[2] = 1;
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = start_l,
                .dir = dir_l,
                .speed = speed,
                .range = path_len,
                .width = 60.0,
                .dmg = ctx.dmg * 0.5,
                .dtype = .magic,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .curve = q_curve,
                .vfx_slot = 0,
            });
            _ = c.projectile.spawnLinear(g, .{
                .src = e,
                .team = team,
                .start = start_r,
                .dir = dir_r,
                .speed = speed,
                .range = path_len,
                .width = 60.0,
                .dmg = ctx.dmg * 0.5,
                .dtype = .magic,
                .pierce = true,
                .ability = ctx.spell.def,
                .color = ctx.spell.def.color,
                .curve = -q_curve,
                .vfx_slot = 0,
            });

            const travel_t = path_len / speed;
            if (g.fields.spawnGroundZone(e, team, target, ctx.spell.def.radius, travel_t + q_tornado_dur + 0.05, 0, 0, .magic)) |idx| {
                const f = &g.fields.list[idx];
                f.slot = 0;
                f.tag = q_tornado_tag;
                f.arm_t = travel_t;
                f.no_vfx = true;
                f.p2 = dir;
                f.cc_amt = 0.02 + 0.01 * (ctx.stats.ap / 100.0);
                f.tick_acc = q_tornado_tick;
                f.hp_ticks = 4;
            }
        },
        1 => {
            // W - Shield of Durand: start up to 2s channel with DR, self-slow & expanding taunt ring
            h.kit.dyn.u[0] = 1;
            h.kit.dyn.u[1] = 0;
            h.cd[1] = 0;
            h.spell.alt_cd[2] = w_max_channel + 0.1;
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnGroundZone(e, team, p, w_min_radius, w_max_channel + 0.10, 0, 0, .magic)) |idx| {
                const f = &g.fields.list[idx];
                f.slot = 1;
                f.follow_owner = true;
            }
            c.startChannel(h, 1, w_max_channel, ctx.cursor, .none, true);
        },
        2 => {
            // E - Justice Punch: backstep then dash forward
            const dir = c.dirTo(p, ctx.cursor);
            h.spell.alt_cd_max[0] = dir.angle();
            h.kit.dyn.u[4] = 1;
            h.kit.dyn.u[5] = @max(1, ctx.spell.rank);
            h.kit.dyn.u[2] = 1;
            if (!c.effect.dashUnit(g, e, .{
                .cursor = p.sub(dir.mul(e_backstep_dist)),
                .range = e_backstep_dist,
                .speed = e_backstep_speed,
                .wall_mode = .stop_at_wall,
            })) {
                beginForwardDash(g, e, h);
            }
        },
        3 => {
            // R - Hero's Entrance: reset W shield, shield allies in zone, 2.75s channel + sky leap to ally's cast-time position
            const max_r = rRange(ctx.spell.rank);
            const ally = findTargetAlly(g, e, ctx.cursor, max_r);
            if (ally.isNone()) return;
            const land_p = c.posOf(g, ally);

            h.spell.alt_cd[1] = 0;
            refreshWPassiveShield(g, e, h);

            const shield_amt = if (h.rank[1] > 0)
                wPassiveShieldAmount(h, if (g.w.get(e, .health)) |hp| hp.max else ctx.stats.hp)
            else
                (100.0 + 0.075 * ctx.stats.hp);
            for (g.heroes[team]) |fh| {
                if (g.aliveUnit(fh) == null) continue;
                if (c.posOf(g, fh).dist(land_p) <= ctx.spell.def.radius) {
                    c.effect.shieldUnit(g, fh, shield_amt, r_shield_dur);
                }
            }

            h.kit.dyn.u[3] = 1;
            h.kit.dyn.pt[0] = land_p;
            g.fields.clearSlot(g, e, 3);
            if (g.fields.spawnGroundZone(e, team, land_p, ctx.spell.def.radius, r_channel_dur + 0.05, 0, 0, .magic)) |idx| {
                const f = &g.fields.list[idx];
                f.slot = 3;
                f.charge_dur = r_channel_dur;
            }
            c.startChannel(h, 3, r_channel_dur, land_p, ally, false);
            g.fx(land_p, .{ .kind = .telegraph_ring, .dur = r_channel_dur, .radius = ctx.spell.def.radius, .inner = 260.0, .team = team, .color = ctx.spell.def.color });
        },
        else => {},
    }
}

pub fn tick(g: *c.Game, e: c.Entity, h: *c.comp.Hero) void {
    const u = g.aliveUnit(e) orelse {
        h.kit.dyn.u[0] = 0;
        h.kit.dyn.u[1] = 0;
        h.kit.dyn.u[3] = 0;
        h.kit.dyn.u[4] = 0;
        g.fields.clearSlot(g, e, 1);
        g.fields.clearSlot(g, e, 3);
        return;
    };

    // W passive shield out-of-combat tracking & restoration
    if (g.w.get(e, .health)) |hp| {
        if (hp.shield < h.spell.alt_cd_max[2] - 0.5) {
            h.spell.alt_cd[1] = wPassiveRecharge(h.level);
        }
        h.spell.alt_cd_max[2] = hp.shield;
        if (hp.last_hit > g.time - 0.1) {
            h.spell.alt_cd[1] = wPassiveRecharge(h.level);
        } else if (h.spell.alt_cd[1] <= 0) {
            refreshWPassiveShield(g, e, h);
        }
    }

    h.kit.dyn.u[1] = if (h.spell.alt_cd[2] > 0 and h.kit.dyn.u[0] == 0) 1 else 0;

    // W active channel maintenance & expanding ring footprint
    if (h.kit.dyn.u[0] == 1) {
        if (!h.kit.dyn.channel.active or h.kit.dyn.channel.slot != 1) {
            releaseW(g, e, h, h.kit.dyn.channel.t);
        } else {
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .slow, .value = w_self_slow, .time = 0.10, .src = e });
            }
            const elapsed = std.math.clamp(w_max_channel - h.kit.dyn.channel.t, 0.0, w_max_channel);
            const frac = std.math.clamp(elapsed / w_ramp_time, 0.0, 1.0);
            const cur_r = w_min_radius + (w_max_radius - w_min_radius) * frac;
            const cur_p = c.posOf(g, e);
            for (&g.fields.list) |*f| {
                if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(e) and f.slot == 1) {
                    f.p = cur_p;
                    f.radius = cur_r;
                    break;
                }
            }
        }
    }

    // R channel phase & skyward leap
    if (h.kit.dyn.u[3] > 0) {
        if (!h.kit.dyn.channel.active or h.kit.dyn.channel.slot != 3) {
            h.kit.dyn.u[3] = 0;
            g.fields.clearSlot(g, e, 3);
            if (g.w.get(e, .mover)) |m| {
                m.dash_t = 0;
                m.dash_dur = 0;
                m.dash_arc_h = 0;
                m.dash_surf_y = 0;
                m.dash_slot = 255;
            }
        } else if (h.kit.dyn.u[3] == 1) {
            const elapsed = r_channel_dur - h.kit.dyn.channel.t;
            if (elapsed >= r_leap_delay) {
                h.kit.dyn.u[3] = 2;
                const cur_p = c.posOf(g, e);
                const land_p = h.kit.dyn.pt[0];
                const dist = cur_p.dist(land_p);
                const fly_dur = @max(0.25, h.kit.dyn.channel.t - 0.05);
                if (dist >= 2.0) {
                    _ = c.effect.dashUnit(g, e, .{
                        .cursor = land_p,
                        .range = dist + 20.0,
                        .speed = dist / fly_dur,
                        .wall_mode = .free,
                        .arc_h = r_leap_arc_h,
                        .slot = 255,
                    });
                }
            }
        }
    }

    // E two-phase dash
    if (h.kit.dyn.u[4] == 1) {
        if (g.w.get(e, .mover)) |m| {
            if (m.dash_t <= 0) beginForwardDash(g, e, h);
        } else {
            h.kit.dyn.u[4] = 0;
        }
    } else if (h.kit.dyn.u[4] == 2) {
        if (g.w.get(e, .mover)) |m| {
            const hit_hero = sweepJusticePunch(g, e, h);
            if (hit_hero or m.dash_t <= 0) {
                if (hit_hero) {
                    m.dash_t = 0;
                    m.dash_dur = 0;
                    c.movement.stop(m);
                }
                g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = h.spell.alt_cd_max[0], .radius = e_hit_radius, .a = &def.abilities[2], .src = e } });
                h.kit.dyn.u[4] = 0;
            }
        } else {
            h.kit.dyn.u[4] = 0;
        }
    }

    // Q tornado ground zones
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.left <= 0 or !f.owner.eql(e) or f.tag != q_tornado_tag) continue;
        if (f.arm_t > 0) {
            f.arm_t = @max(0.0, f.arm_t - c.dt);
            if (f.arm_t == 0) {
                f.no_vfx = false;
                g.emit(.{ .area = .{ .p = f.p, .dir = f.p2.angle(), .radius = f.radius, .a = &def.abilities[0], .src = e } });
            }
            continue;
        }
        f.p = f.p.add(f.p2.mul(q_tornado_move_speed * c.dt));
        f.tick_acc -= c.dt;
        if (f.tick_acc <= 0 and f.hp_ticks > 0) {
            f.tick_acc += q_tornado_tick;
            f.hp_ticks -= 1;
            const hits = c.effect.queryCircle(g, e, u.team, f.p, f.radius, .{});
            for (hits.slice()) |dst| {
                const dhp = g.w.get(dst, .health) orelse continue;
                const du = g.w.get(dst, .unit) orelse continue;
                var tdmg = dhp.max * f.cc_amt;
                if (du.kind.wild()) tdmg = @min(tdmg, q_monster_tick_cap);
                g.hit(.{ .src = e, .dst = dst, .amount = tdmg, .dtype = .magic, .flags = .{ .ability = true }, .style = .zone_magic });
            }
        }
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
    _ = st;
    _ = ehp;
    if (slot == 1) {
        if (h.kit.dyn.u[0] == 1) {
            const elapsed = w_max_channel - h.kit.dyn.channel.t;
            if (elapsed >= w_ramp_time or dist > 320.0) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
                return true;
            }
            return false;
        }
        if (dist <= 320.0) {
            g.command(e, .{ .cast = .{ .slot = 1, .at = p } });
            return true;
        }
        return false;
    }
    if (h.kit.dyn.u[0] == 1) return false;
    switch (slot) {
        0 => if (dist <= a.range * 0.92) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(vel.mul(0.22)) } });
            return true;
        },
        2 => if (dist >= 150.0 and dist <= a.range * 0.95) {
            g.command(e, .{ .cast = .{ .slot = 2, .at = tp } });
            return true;
        },
        3 => {
            const max_r = rRange(h.rank[3]);
            const ally = findTargetAlly(g, e, tp, max_r);
            if (!ally.isNone()) {
                const ahp = g.w.get(ally, .health) orelse return false;
                if (ahp.hp < ahp.max * 0.70 and c.posOf(g, ally).dist(tp) <= a.radius * 0.85) {
                    g.command(e, .{ .cast = .{ .slot = 3, .at = c.posOf(g, ally) } });
                    return true;
                }
            }
        },
        else => {},
    }
    return false;
}

test "galio passive colossal smash deals aoe magic damage and ability hit reduces cd" {
    const g = try c.testDuel(.galio);
    defer g.destroy();
    const hero = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6520, .y = 7000 });
    const dummy = g.w.spawnWith(.{
        .pos = c.comp.Position{ .p = .{ .x = 6650, .y = 7000 }, .prev = .{ .x = 6650, .y = 7000 } },
        .unit = c.comp.Unit{ .kind = .melee, .team = 1, .radius = 35.7 },
        .health = c.comp.Health{ .hp = 2000, .max = 2000 },
        .stats = c.data.Stats{ .hp = 2000, .armor = 0, .mr = 0 },
    });
    g.tick();
    c.runSim(g, 0.05);
    const h = g.w.get(hero, .hero).?;
    h.mp = g.w.get(hero, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;
    const dhp = g.w.get(dummy, .health).?;
    const dummy_before = dhp.hp;

    try std.testing.expect(h.spell.alt_cd[0] <= 0);
    g.command(hero, .{ .attack = foe });
    c.runSim(g, 1.1);
    g.command(hero, .stop);
    try std.testing.expect(h.spell.alt_cd[0] > 0);
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(dhp.hp < dummy_before);

    const cd_before_q = h.spell.alt_cd[0];
    g.command(hero, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.8);
    try std.testing.expect(h.spell.alt_cd[0] < cd_before_q - 2.0);
}

test "galio Q converging winds and W charge taunt and DR" {
    const g = try c.testDuel(.galio);
    defer g.destroy();
    const hero = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6620, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(hero, .hero).?;
    const hp = g.w.get(hero, .health).?;
    const fhp = g.w.get(foe, .health).?;
    h.mp = g.w.get(hero, .stats).?.mp;
    hp.hp = hp.max;
    fhp.hp = fhp.max;

    // Q cast deals initial curved windblasts + 2s tornado ticks (slot 0 field hidden until convergence)
    g.command(hero, .{ .cast = .{ .slot = 0, .at = .{ .x = 6620, .y = 7000 } } });
    c.runSim(g, 0.30);
    var saw_q_curve = false;
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        if (pr.get(.proj).vfx_slot == 0 and @abs(pr.get(.proj).curve) >= 200.0) saw_q_curve = true;
    }
    try std.testing.expect(saw_q_curve);
    c.runSim(g, 0.25);
    const after_blast = fhp.hp;
    try std.testing.expect(after_blast < fhp.max);
    c.runSim(g, 2.2);
    try std.testing.expect(fhp.hp < after_blast);

    // W channel grants DR, spawns expanding slot 1 field, and releases taunt on recast
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();
    fhp.hp = fhp.max;
    const mult_off = damageMult(g, hero, h, .magic);
    try std.testing.expect(mult_off == 1.0);

    g.command(hero, .{ .cast = .{ .slot = 1, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 1.3);
    const mult_on = damageMult(g, hero, h, .magic);
    try std.testing.expect(mult_on < 0.70);
    var saw_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.left > 0 and f.owner.eql(hero) and f.slot == 1 and f.radius >= w_max_radius - 5.0) saw_w_field = true;
    }
    try std.testing.expect(saw_w_field);

    g.command(hero, .{ .cast = .{ .slot = 1, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 0.1);
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.taunt));
    try std.testing.expect(h.cd[1] > 0);
}

test "galio E justice punch knocks up and R hero entrance shields and taunts" {
    const g = try c.testDuel(.galio);
    defer g.destroy();
    const hero = g.player;
    const ally = g.heroes[0][1];
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.teleport(ally, .{ .x = 7400, .y = 7000 });
    g.tick();
    c.runSim(g, 0.05);

    const h = g.w.get(hero, .hero).?;
    h.mp = g.w.get(hero, .stats).?.mp;
    const fhp = g.w.get(foe, .health).?;
    fhp.hp = fhp.max;

    // E backstep + forward punch hits foe
    g.command(hero, .{ .cast = .{ .slot = 2, .at = .{ .x = 6850, .y = 7000 } } });
    c.runSim(g, 0.8);
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));

    // Wait out cast_lock and test R on ally near foe
    c.runSim(g, 1.0);
    g.teleport(foe, .{ .x = 7520, .y = 7000 });
    g.tick();
    fhp.hp = fhp.max;
    h.mp = g.w.get(hero, .stats).?.mp;

    g.command(hero, .{ .cast = .{ .slot = 3, .at = .{ .x = 7400, .y = 7000 } } });
    c.runSim(g, 0.2);
    try std.testing.expect(g.w.get(ally, .health).?.shield > 0);
    var saw_r_tele = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).inner > 0) saw_r_tele = true;
    }
    try std.testing.expect(saw_r_tele);
    c.runSim(g, 2.7);
    try std.testing.expect(c.posOf(g, hero).dist(.{ .x = 7400, .y = 7000 }) < 100.0);
    try std.testing.expect(fhp.hp < fhp.max);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.knockup));
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.taunt));
}
