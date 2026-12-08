//! Trundle (特朗德尔): melee bruiser/juggernaut with death-sustain passive, AD-stealing bite,
//! Frozen Domain buff zone, Pillar of Ice terrain knockback/slow, and Subjugate HP/resist drain.
const c = @import("common.zig");
const style = @import("../../style.zig");

const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const w_radius: f32 = 750;
const w_duration: f32 = 8.0;
const e_range: f32 = 1000;
const e_wall_radius: f32 = 95;
const e_knock_radius: f32 = 200;
const e_slow_radius: f32 = 260;
const e_knockback: f32 = 225;
const e_duration: f32 = 6.0;
const r_range: f32 = 650;
const r_duration: f32 = 8.0;
const r_dot_duration: f32 = 4.0;
const r_tick_interval: f32 = 0.5;
const passive_range: f32 = 1400;
const q_buff_dur: f32 = 5.0;
const q_prime_dur: f32 = 6.0;

const tag_q_steal: f32 = 1.0;
const tag_r_steal: f32 = 2.0;

pub const def: c.data.HeroDef = .{
    .name = "特朗德尔",
    .title = "巨魔之王",
    .role = "战士 / 坦克",
    .lore = "寒冰巨魔之王挥舞不化冰棒，吸取强敌之力以碾碎一切防线。",
    .passive = .{ "国王的贡献", "附近1400码内敌人死亡时，回复目标最大生命值1.8%-5.94%（随等级提升）的生命值。" },
    .base = .{
        .hp = 650,
        .mp = 340,
        .hp_regen = 1.4,
        .mp_regen = 1.5,
        .ad = 68,
        .armor = 37,
        .mr = 32,
        .attack_speed = 0.67,
        .ms = 350,
        .range = 175,
    },
    .per = .{
        .hp = 110,
        .mp = 45,
        .hp_regen = 0.17,
        .mp_regen = 0.12,
        .ad = 4.0,
        .armor = 4.5,
        .mr = 2.05,
        .as_pct = 0.029,
    },
    .projectile_speed = 0,
    .visual_base = .brawl,
    .resource = .mana,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{
        .dorans_blade,
        .ravenous_hydra,
        .merc_treads,
        .trinity_force,
        .steraks_gage,
        .spirit_visage,
        .jaksho,
    },
    .abilities = .{
        .{
            .name = "咬",
            .desc = "强化下次普攻附加10/30/50/70/90(+15%-55%总AD)物理伤害与短暂75%减速，并从目标偷取AD。",
            .kind = .special,
            .style = .arc_slash,
            .cd = 3.5,
            .mana = 20,
            .dtype = .physical,
            .range = 175,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "冰霜领域",
            .desc = "在目标位置展开8秒冰霜领域，在其中获得30%-90%攻速、20%-52%移速与25%治疗效果提升。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 18,
            .cd_per = 1,
            .mana = 40,
            .dtype = .physical,
            .range = 750,
            .radius = 750,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "冰柱",
            .desc = "在目标位置立起持续6秒的冰柱地形，击退225码并减速周围敌人34%-50%。",
            .kind = .special,
            .style = .wall_field,
            .cd = 21,
            .cd_per = 1.5,
            .mana = 75,
            .dtype = .physical,
            .range = 1000,
            .radius = 260,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "压榨",
            .desc = "吸取敌方英雄20%/25%/30%(+2%/100AP)最大生命值并等量治疗自己，同时偷取其40%护甲与魔抗持续8秒。",
            .kind = .special,
            .style = .ult_control,
            .cd = 120,
            .cd_per = 20,
            .mana = 100,
            .dtype = .magic,
            .range = 650,
            .windup = 0.25,
            .recover = 0.1,
        },
    },
};

fn qGainAd(rank: u8) f32 {
    return 20.0 + 5.0 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}

fn qStealAd(rank: u8) f32 {
    return 10.0 + 2.5 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}

fn wBonusAs(rank: u8) f32 {
    return 0.30 + 0.15 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}

fn wBonusMs(rank: u8) f32 {
    return 0.20 + 0.08 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}

fn eSlowAmt(rank: u8) f32 {
    return 0.34 + 0.04 * @as(f32, @floatFromInt(c.rankIdx(rank, 5)));
}

fn setUniqueStatDebuff(b: *c.comp.Buffs, src: Entity, tag: f32, stat_delta: c.data.Stats, dur: f32) void {
    for (&b.list) |*x| {
        if (x.kind == .stats and x.src.eql(src) and x.value == tag) {
            x.stats = stat_delta;
            x.time = dur;
            x.dur = 0;
            b.settle();
            return;
        }
    }
    b.add(.{ .kind = .stats, .value = tag, .time = dur, .stats = stat_delta, .src = src });
}

fn clampRange(origin: Vec2, target: Vec2, max_range: f32) Vec2 {
    const d = target.sub(origin);
    return if (d.len() > max_range) origin.add(d.norm().mul(max_range)) else target;
}

fn healFromTribute(g: *Game, e: Entity, h: *const c.comp.Hero, victim_max_hp: f32) void {
    const frac = c.effect.levelLerp(h.level, 0.018, 0.0594);
    _ = c.effect.healUnit(g, e, e, victim_max_hp * frac);
}

fn heroAliveMask(g: *Game, team: u8) u8 {
    var mask: u8 = 0;
    for (g.heroes[team], 0..) |foe, i| {
        if (g.aliveUnit(foe) != null and !g.hollow(foe)) {
            mask |= @as(u8, 1) << @intCast(i);
        }
    }
    return mask;
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    const pos = c.posOf(g, e);
    const enemy_team: u8 = 1 - u.team;

    // Passive: King's Tribute — heal when nearby non-structure units or enemy heroes die.
    if (d.u[0] == 0) {
        d.u[0] = 1;
        d.u[1] = heroAliveMask(g, enemy_team);
    } else {
        const cur_mask = heroAliveMask(g, enemy_team);
        const died_mask = d.u[1] & ~cur_mask;
        d.u[1] = cur_mask;
        for (g.heroes[enemy_team], 0..) |foe, i| {
            if (((died_mask >> @intCast(i)) & 1) == 0) continue;
            const fhp = g.w.get(foe, .health) orelse continue;
            const fpos = c.posOf(g, foe);
            if (fpos.dist(pos) <= passive_range) healFromTribute(g, e, h, fhp.max);
        }
    }

    for (g.w.dead.items, 0..) |dead_e, idx| {
        var dup = false;
        for (g.w.dead.items[0..idx]) |prev| {
            if (prev.eql(dead_e)) {
                dup = true;
                break;
            }
        }
        if (dup) continue;
        const du = g.w.get(dead_e, .unit) orelse continue;
        if (du.alive or du.kind == .hero or du.kind.structure() or du.team == u.team) continue;
        const dhp = g.w.get(dead_e, .health) orelse continue;
        if (c.posOf(g, dead_e).dist(pos) <= passive_range) healFromTribute(g, e, h, dhp.max);
    }

    // E windup telegraph.
    if (h.cast.slot == 2) {
        if (d.u[6] == 0) {
            d.u[6] = 1;
            const center = clampRange(pos, h.cast.at, e_range);
            g.fx(center, .{
                .kind = .telegraph_ring,
                .dur = h.cast.t + c.dt,
                .radius = e_slow_radius,
                .inner = e_wall_radius,
                .team = u.team,
                .color = style.vfx_pal.ice,
            });
        }
    } else {
        d.u[6] = 0;
    }
    d.u[7] = if (h.cast.slot == 3) 1 else 0;

    // Q primed window and AD buff timers.
    if (d.f[0] > 0) d.f[0] = @max(0, d.f[0] - c.dt);
    if (d.f[1] > 0) d.f[1] = @max(0, d.f[1] - c.dt);

    // W Frozen Domain active zone check.
    if (d.f[2] > 0) {
        d.f[2] = @max(0, d.f[2] - c.dt);
        d.u[4] = if (d.f[2] > 0 and pos.dist(d.pt[0]) <= w_radius) 1 else 0;
    } else {
        d.u[4] = 0;
    }

    // E Pillar of Ice slow aura.
    if (d.f[3] > 0) {
        d.f[3] = @max(0, d.f[3] - c.dt);
        if (d.f[3] > 0) {
            const slow_amt = eSlowAmt(d.u[5]);
            const targets = c.effect.queryCircle(g, e, u.team, d.pt[1], e_slow_radius, .{});
            for (targets.slice()) |dst| {
                _ = c.effect.applyCc(g, e, dst, .slow, 0.25, slow_amt);
            }
        }
    }

    // R Subjugate DoT + resistance steal duration.
    if (d.f[4] > 0) {
        d.f[4] = @max(0, d.f[4] - c.dt);
        if (d.f[7] > 0 and !d.ent[0].isNone() and g.aliveUnit(d.ent[0]) != null) {
            d.f[8] -= c.dt;
            if (d.f[8] <= 0) {
                d.f[8] += r_tick_interval;
                const ticks_total = r_dot_duration / r_tick_interval;
                const chunk = @min(d.f[7], (d.f[9] * 0.5) / ticks_total);
                d.f[7] = @max(0, d.f[7] - chunk);
                g.hit(.{ .src = e, .dst = d.ent[0], .amount = chunk, .dtype = .magic, .flags = .{ .ability = true }, .style = .ult_control });
                if (g.w.get(d.ent[0], .stats)) |dst_st| {
                    if (g.w.get(e, .stats)) |my_st| {
                        _ = c.effect.healUnit(g, e, e, c.combat.mitigate(chunk, .magic, my_st.*, dst_st.*));
                    }
                }
            }
        }
        if (d.f[4] <= 0) {
            d.f[5] = 0;
            d.f[6] = 0;
            d.f[7] = 0;
            d.f[8] = 0;
            d.f[9] = 0;
            d.ent[0] = .none;
        }
    }
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    const d = c.dynConst(h);
    if (d.f[1] > 0) s.ad += qGainAd(d.u[2]);
    if (d.u[4] == 1) {
        s.as_pct += wBonusAs(d.u[3]);
        s.ms *= 1.0 + wBonusMs(d.u[3]);
    }
    if (d.f[4] > 0) {
        s.armor += d.f[5];
        s.mr += d.f[6];
    }
}

pub fn extraRange(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).f[0] > 0) 25.0 else 0;
}

pub fn healAmp(h: *const c.comp.Hero) f32 {
    return if (c.dynConst(h).u[4] == 1) 1.25 else 1.0;
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return c.dynConst(h).f[0] > 0;
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, _: Entity) c.kit_api.BasicAttackMod {
    const d = c.dynConst(h);
    if (d.f[0] <= 0) return .{};
    const st = g.w.get(e, .stats) orelse return .{};
    const r = c.rankIdx(d.u[2], 5);
    const rf: f32 = @floatFromInt(r);
    const bonus = (10.0 + 20.0 * rf) + (0.15 + 0.10 * rf) * st.ad;
    return .{ .extra_phys = bonus, .hit_style = .arc_slash, .instant = true, .vfx_slot = 0 };
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);
    if (d.f[0] <= 0) return;
    d.f[0] = 0;
    d.f[1] = q_buff_dur;
    _ = c.effect.applyCc(g, e, target, .slow, 0.1, 0.75);
    if (g.w.get(target, .buffs)) |tb| {
        const steal = qStealAd(d.u[2]);
        setUniqueStatDebuff(tb, e, tag_q_steal, .{ .ad = -steal }, q_buff_dur);
    }
}

pub fn canCast(g: *Game, e: Entity, _: *const c.comp.Hero, slot: u8, _: ?Vec2) bool {
    if (slot == 3) return !c.nearestHero(g, e, c.posOf(g, e), r_range).isNone();
    return true;
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const d = c.dyn(ctx.h);
    const u = g.w.get(ctx.e, .unit) orelse return;
    const pos = c.posOf(g, ctx.e);

    switch (ctx.spell.origin_slot) {
        0 => {
            d.f[0] = q_prime_dur;
            d.u[2] = ctx.spell.rank;
            if (g.w.get(ctx.e, .attack)) |at| at.cd = 0;
        },
        1 => {
            const center = clampRange(pos, ctx.cursor, w_radius);
            d.pt[0] = center;
            d.f[2] = w_duration;
            d.u[3] = ctx.spell.rank;
            d.u[4] = if (pos.dist(center) <= w_radius) 1 else 0;
            g.fields.clearSlot(g, ctx.e, 1);
            if (g.fields.spawnGroundZone(ctx.e, u.team, center, w_radius, w_duration, 0, 0, .physical)) |idx| {
                g.fields.list[idx].slot = 1;
            }
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = w_radius, .a = ctx.spell.def, .src = ctx.e } });
        },
        2 => {
            const center = clampRange(pos, ctx.cursor, e_range);
            g.fields.clearSlot(g, ctx.e, 2);
            if (g.fields.spawnTerrainWall(g, ctx.e, u.team, center, e_wall_radius, e_duration)) |w_idx| {
                g.fields.list[w_idx].slot = 2;
                g.fields.list[w_idx].no_vfx = true;
            }
            if (g.fields.spawnGroundZone(ctx.e, u.team, center, e_slow_radius, e_duration, 0, 0, .physical)) |z_idx| {
                g.fields.list[z_idx].slot = 2;
            }
            d.pt[1] = center;
            d.f[3] = e_duration;
            d.u[5] = ctx.spell.rank;
            const knock_hits = c.effect.queryCircle(g, ctx.e, u.team, center, e_knock_radius, .{});
            for (knock_hits.slice()) |dst| c.kits.displace(g, dst, center, e_knockback);
            const slow_amt = eSlowAmt(ctx.spell.rank);
            const slow_hits = c.effect.queryCircle(g, ctx.e, u.team, center, e_slow_radius, .{});
            for (slow_hits.slice()) |dst| _ = c.effect.applyCc(g, ctx.e, dst, .slow, 0.35, slow_amt);
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = e_slow_radius, .a = ctx.spell.def, .src = ctx.e, .push = e_knockback } });
        },
        3 => {
            var tgt = c.nearestHero(g, ctx.e, ctx.cursor, 250);
            if (!tgt.isNone()) {
                const tu = g.w.get(tgt, .unit) orelse return;
                if (c.posOf(g, tgt).dist(pos) > r_range + tu.radius) tgt = .none;
            }
            if (tgt.isNone()) tgt = c.nearestHero(g, ctx.e, pos, r_range);
            if (tgt.isNone()) return;

            const dst_hp = g.w.get(tgt, .health) orelse return;
            const dst_st = (g.w.get(tgt, .stats) orelse return).*;
            const r = c.rankIdx(ctx.spell.rank, 3);
            const pct = 0.20 + 0.05 * @as(f32, @floatFromInt(r)) + 0.02 * (ctx.stats.ap / 100.0);
            const total_dmg = dst_hp.max * pct;
            const immediate_dmg = total_dmg * 0.5;

            g.hit(.{ .src = ctx.e, .dst = tgt, .amount = immediate_dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style });
            _ = c.effect.healUnit(g, ctx.e, ctx.e, c.combat.mitigate(immediate_dmg, .magic, ctx.stats, dst_st));

            const steal_ar = dst_st.armor * 0.40;
            const steal_mr = dst_st.mr * 0.40;
            if (g.w.get(tgt, .buffs)) |tb| {
                setUniqueStatDebuff(tb, ctx.e, tag_r_steal, .{ .armor = -steal_ar, .mr = -steal_mr }, r_duration);
            }
            d.f[4] = r_duration;
            d.f[5] = steal_ar;
            d.f[6] = steal_mr;
            d.f[7] = total_dmg * 0.5;
            d.f[8] = r_tick_interval;
            d.f[9] = total_dmg;
            d.ent[0] = tgt;

            const tgt_pos = c.posOf(g, tgt);
            g.fields.clearSlot(g, ctx.e, 3);
            if (g.fields.spawnTether(ctx.e, tgt, u.team, pos, 0, r_dot_duration, 0, .magic)) |t_idx| {
                g.fields.list[t_idx].slot = 3;
                g.fields.list[t_idx].resolve_pull = false;
            }
            // Four symmetric arching icy drain tendrils + crimson core wisp from target to Trundle.
            const delta = pos.sub(tgt_pos);
            const dist = @max(delta.len(), 120.0);
            const fwd = delta.norm();
            const right = Vec2.init(-fwd.y, fwd.x);
            const mid_base = tgt_pos.lerp(pos, 0.45);
            const bows = [_]struct { lat: f32, w: f32, up: f32, dur: f32, col: [3]f32 }{
                .{ .lat = -0.46, .w = 18.0, .up = 1.05, .dur = 0.44, .col = style.ui.mp },
                .{ .lat = -0.20, .w = 16.0, .up = 1.32, .dur = 0.40, .col = style.vfx_pal.ice },
                .{ .lat = 0.20, .w = 16.0, .up = 1.32, .dur = 0.40, .col = style.vfx_pal.ice },
                .{ .lat = 0.46, .w = 18.0, .up = 1.05, .dur = 0.44, .col = style.ui.mp },
                .{ .lat = 0.0, .w = 14.0, .up = 1.18, .dur = 0.46, .col = style.vfx_pal.blood },
            };
            for (bows) |bw| {
                g.fx(tgt_pos, .{
                    .kind = .bezier_arc,
                    .dur = bw.dur,
                    .radius = dist,
                    .width = bw.w,
                    .up = bw.up,
                    .mid = mid_base.add(right.mul(dist * bw.lat)),
                    .to = pos,
                    .color = bw.col,
                });
            }
            g.emit(.{ .area = .{ .p = tgt_pos, .dir = c.dirTo(tgt_pos, pos).angle(), .radius = r_range * 0.35, .a = ctx.spell.def, .src = ctx.e } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *c.comp.Hero, st: *c.data.Stats, p: Vec2, slot: u8, a: *const c.data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const c.comp.Health) bool {
    const my_hp = g.w.get(e, .health) orelse return false;
    switch (slot) {
        3 => if (dist <= a.range and (ehp.hp > ehp.max * 0.25 or my_hp.hp < my_hp.max * 0.85)) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        2 => if (dist <= a.range * 0.92 and dist > st.range + 40) {
            const behind = tp.add(vel.mul(0.2)).add(c.dirTo(p, tp).mul(110));
            g.command(e, .{ .cast = .{ .slot = slot, .at = behind } });
            return true;
        },
        1 => if (c.dynConst(h).f[2] <= 0 and dist <= w_radius) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p.lerp(tp, 0.5) } });
            return true;
        },
        0 => if (dist <= st.range + 150) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = tp } });
            return true;
        },
        else => {},
    }
    return false;
}

test "trundle passive heals when nearby enemy dies" {
    const g = try c.testDuel(.trundle);
    defer g.destroy();

    const p = g.player;
    const ppos = c.posOf(g, p);
    const foe = g.heroes[1][0];
    const hp = g.w.get(p, .health).?;
    hp.hp = hp.max * 0.5;
    const before_hp = hp.hp;

    const minion = g.spawnMinion(.melee, 1, 1, ppos.add(.{ .x = 300, .y = 0 }), false);
    g.tick();
    const mhp = g.w.get(minion, .health).?.max;
    g.hit(.{ .src = foe, .dst = minion, .amount = 9999, .dtype = .true_damage });
    c.runSim(g, 0.1);

    try std.testing.expect(hp.hp > before_hp + mhp * 0.04);
}

const std = @import("std");

test "trundle Q empowers attack, slows, and steals AD" {
    const g = try c.testDuel(.trundle);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 140, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const p_ad0 = g.w.get(p, .stats).?.ad;
    const f_ad0 = g.w.get(foe, .stats).?.ad;
    const f_hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = c.posOf(g, foe) } });
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.5);
    g.command(p, .stop);
    c.runSim(g, 0.05);

    try std.testing.expect(g.w.get(foe, .health).?.hp < f_hp0);
    try std.testing.expectApproxEqAbs(p_ad0 + 40.0, g.w.get(p, .stats).?.ad, 0.5);
    try std.testing.expectApproxEqAbs(f_ad0 - 20.0, g.w.get(foe, .stats).?.ad, 0.5);
}

test "trundle W grants AS, MS, and +25% heal amp inside domain" {
    const g = try c.testDuel(.trundle);
    defer g.destroy();

    const p = g.player;
    const spot = c.posOf(g, p);
    c.runSim(g, 0.05);
    const as0 = g.w.get(p, .stats).?.as_pct;
    const ms0 = g.w.get(p, .stats).?.ms;

    g.command(p, .{ .cast = .{ .slot = 1, .at = spot } });
    c.runSim(g, 0.1);

    var has_w_field = false;
    for (g.fields.list) |f| if (f.kind == .ground_zone and f.slot == 1 and f.left > 0) {
        has_w_field = true;
        break;
    };
    try std.testing.expect(has_w_field);
    try std.testing.expectApproxEqAbs(as0 + 0.90, g.w.get(p, .stats).?.as_pct, 0.01);
    try std.testing.expectApproxEqAbs(ms0 * 1.52, g.w.get(p, .stats).?.ms, 1.0);
    try std.testing.expectApproxEqAbs(@as(f32, 1.25), c.kits.healAmp(g.w.get(p, .hero).?), 0.01);

    g.teleport(p, spot.add(.{ .x = 900, .y = 0 }));
    c.runSim(g, 0.05);
    try std.testing.expectApproxEqAbs(as0, g.w.get(p, .stats).?.as_pct, 0.01);
    try std.testing.expectApproxEqAbs(@as(f32, 1.0), c.kits.healAmp(g.w.get(p, .hero).?), 0.01);
}

test "trundle E emits windup telegraph, spawns slotted terrain pillar & slow zone, knocks back, and slows" {
    const g = try c.testDuel(.trundle);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    const spot = c.posOf(g, p);
    const foe_start = spot.add(.{ .x = 320, .y = 0 });
    g.teleport(foe, foe_start);
    g.tick();
    c.runSim(g, 0.05);

    g.command(p, .{ .cast = .{ .slot = 2, .at = spot.add(.{ .x = 240, .y = 0 }) } });
    c.runSim(g, 0.1);
    var saw_e_telegraph = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == e_slow_radius) {
        saw_e_telegraph = true;
    };
    try std.testing.expect(saw_e_telegraph);

    c.runSim(g, 0.4);

    try std.testing.expect(c.posOf(g, foe).x > foe_start.x + 80);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    var has_wall = false;
    var has_zone = false;
    for (g.fields.list) |f| {
        if (f.kind == .terrain_wall and f.slot == 2 and f.no_vfx and f.left > 0) has_wall = true;
        if (f.kind == .ground_zone and f.slot == 2 and f.radius == e_slow_radius and f.left > 0) has_zone = true;
    }
    try std.testing.expect(has_wall);
    try std.testing.expect(has_zone);
}

test "trundle R spawns drain tether & bezier arcs, heals, and steals 40% armor and MR" {
    const g = try c.testDuel(.trundle);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.w.get(p, .hero).?.mp = g.w.get(p, .stats).?.mp;
    const spot = c.posOf(g, p);
    g.teleport(foe, spot.add(.{ .x = 300, .y = 0 }));
    g.tick();
    c.runSim(g, 0.05);

    const p_hp = g.w.get(p, .health).?;
    p_hp.hp = p_hp.max * 0.4;
    const p_hp0 = p_hp.hp;
    const p_ar0 = g.w.get(p, .stats).?.armor;
    const p_mr0 = g.w.get(p, .stats).?.mr;
    const f_ar0 = g.w.get(foe, .stats).?.armor;
    const f_mr0 = g.w.get(foe, .stats).?.mr;
    const f_hp0 = g.w.get(foe, .health).?.hp;

    g.command(p, .{ .cast = .{ .slot = 3, .at = c.posOf(g, foe) } });
    c.runSim(g, 0.35);

    var bezier_count: usize = 0;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| if (fr.get(.fx).kind == .bezier_arc) {
        bezier_count += 1;
    };
    try std.testing.expectEqual(@as(usize, 5), bezier_count);

    var has_tether = false;
    for (g.fields.list) |f| if (f.kind == .tether and f.slot == 3 and !f.resolve_pull and f.left > 0) {
        has_tether = true;
        break;
    };
    try std.testing.expect(has_tether);
    try std.testing.expect(g.w.get(foe, .health).?.hp < f_hp0);
    try std.testing.expect(p_hp.hp > p_hp0);
    try std.testing.expectApproxEqAbs(p_ar0 + f_ar0 * 0.40, g.w.get(p, .stats).?.armor, 0.5);
    try std.testing.expectApproxEqAbs(p_mr0 + f_mr0 * 0.40, g.w.get(p, .stats).?.mr, 0.5);
    try std.testing.expectApproxEqAbs(f_ar0 * 0.60, g.w.get(foe, .stats).?.armor, 0.5);
    try std.testing.expectApproxEqAbs(f_mr0 * 0.60, g.w.get(foe, .stats).?.mr, 0.5);
}
