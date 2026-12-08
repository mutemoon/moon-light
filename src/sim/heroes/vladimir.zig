//! Clean-room implementation of Vladimir (弗拉基米尔) from `docs/wiki/vladimir.md`.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const dt = c.dt;
const effect = c.effect;
const style = @import("../../style.zig");

const tag_r_plague: u8 = 1;
const buff_r_plague_tag: f32 = 37.0;

const q_range: f32 = 600;
const w_radius: f32 = 350;
const w_dur: f32 = 2.0;
const e_radius: f32 = 600;
const e_charge_dur: f32 = 1.0;
const r_range: f32 = 625;
const r_radius: f32 = 375;
const r_dur: f32 = 4.0;

pub const def: data.HeroDef = .{
    .name = "弗拉基米尔",
    .title = "猩红收割者",
    .role = "法师",
    .lore = "操纵鲜血与生命契约的猩红法师，法强与生命值相互转化并借血池与瘟疫主宰团战。",
    .passive = .{ "血色契约", "额外生命值转化为3.3%法术强度，法术强度转化为160%额外生命值。" },
    .base = .{
        .hp = 607,
        .mp = 0,
        .hp_regen = 1.4,
        .mp_regen = 0,
        .ad = 55,
        .armor = 27,
        .mr = 30,
        .attack_speed = 0.658,
        .ms = 330,
        .range = 450,
    },
    .per = .{
        .hp = 110,
        .mp = 0,
        .hp_regen = 0.12,
        .mp_regen = 0,
        .ad = 3.0,
        .armor = 4.5,
        .mr = 1.3,
        .as_pct = 0.02,
    },
    .projectile_speed = 1600,
    .visual_base = .pyre,
    .resource = .none,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_ring, .ionian_boots, .riftmaker, .liandrys, .rabadons, .zhonyas, .spirit_visage },
    .abilities = .{
        .{
            .name = "吸血",
            .desc = "吸取目标生命造成魔法伤害并回复自身生命；叠满两层触发血红脉冲大幅强化伤害与治疗。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 9.0,
            .cd_per = 1.1,
            .mana = 0,
            .dmg = 80,
            .dmg_per = 20,
            .ap = 0.60,
            .dtype = .magic,
            .range = q_range,
            .windup = 0.25,
            .recover = 0.1,
        },
        .{
            .name = "血池",
            .desc = "消耗15%当前生命化为血池2秒，期间不可选中并减速且持续伤害周围敌人。",
            .kind = .special,
            .style = .buff_haste,
            .cd = 28,
            .cd_per = 3,
            .mana = 0,
            .dmg = 20,
            .dmg_per = 13.75,
            .dtype = .magic,
            .radius = w_radius,
            .windup = 0,
            .recover = 0,
            .cc = .slow,
            .cc_amt = 0.40,
            .cc_dur = 0.6,
        },
        .{
            .name = "血之潮汐",
            .desc = "消耗最大生命值蓄力释放鲜血波浪，蓄力越久伤害越高并减速敌人。",
            .kind = .special,
            .style = .zone_magic,
            .cd = 13,
            .cd_per = 2,
            .mana = 0,
            .dmg = 30,
            .dmg_per = 15,
            .ap = 0.35,
            .dtype = .magic,
            .range = e_radius,
            .radius = e_radius,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "血之瘟疫",
            .desc = "感染区域内敌人使其受到伤害提高10%，4秒后引爆造成魔法伤害并治疗弗拉基米尔。",
            .kind = .special,
            .style = .ult_burst,
            .cd = 120,
            .cd_per = 0,
            .mana = 0,
            .dmg = 150,
            .dmg_per = 100,
            .ap = 0.70,
            .dtype = .magic,
            .range = r_range,
            .radius = r_radius,
            .windup = 0.2,
            .recover = 0.1,
        },
    },
};

pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const lv: f32 = @floatFromInt(h.level -| 1);
    const base_hp = def.base.hp + def.per.hp * lv;
    const bonus_hp = @max(0.0, s.hp - base_hp);
    const base_ap = @max(0.0, s.ap);
    s.ap += bonus_hp * 0.033;
    s.hp += base_ap * 1.60;
}

pub fn untargetable(h: *const comp.Hero) bool {
    return h.spell.alt_cd[1] > 0;
}

pub fn ghost(h: *const comp.Hero) bool {
    return h.spell.alt_cd[1] > 0;
}

pub fn castVariant(h: *const comp.Hero, slot: u8) u8 {
    if (slot == 0 and h.kit.dyn.u[0] >= 2) return 1;
    return 0;
}

fn killE_Telegraph(g: *Game, team: u8) void {
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| {
        const fx_c = fr.get(.fx);
        if (fx_c.kind == .telegraph_ring and fx_c.radius == e_radius and fx_c.team == team) {
            g.w.kill(fr.e);
        }
    }
}

pub fn canCast(g: *Game, e: Entity, h: *const comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = cursor;
    if (h.spell.alt_cd[1] > 0) return false;
    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 2 and (slot == 0 or slot == 3)) return false;
    if (slot == 0) {
        return !c.nearestEnemy(g, e, c.posOf(g, e), q_range).isNone();
    }
    return true;
}

pub fn intercept(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2) bool {
    _ = cursor;
    if (slot == 2 and h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 2) {
        releaseE(g, e, h);
        return true;
    }
    return false;
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = cursor;
    _ = target;
    if (slot == 2) releaseE(g, e, h);
}

fn isPlagued(g: *const Game, owner: Entity, dst: Entity) bool {
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.tag == tag_r_plague and f.left > 0 and f.owner.eql(owner) and f.target.eql(dst)) {
            return true;
        }
    }
    return false;
}

pub fn onDamageDealt(g: *Game, src: Entity, dst: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    _ = h;
    _ = tu;
    if (!flags.proc and dealt > 0 and isPlagued(g, src, dst)) {
        g.hit(.{ .src = src, .dst = dst, .amount = dealt * 0.10, .dtype = .true_damage, .flags = .{ .proc = true } });
    }
}

pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    const team = c.teamOf(g, e);
    if (h.kit.dyn.u[0] >= 2 and h.spell.alt_cd[0] <= 0) {
        h.kit.dyn.u[0] = 0;
    }
    if (h.kit.dyn.f[2] > 0) {
        h.kit.dyn.f[2] = @max(0.0, h.kit.dyn.f[2] - dt);
    }
    if (h.kit.dyn.f[4] > 0) {
        h.kit.dyn.f[4] = @max(0.0, h.kit.dyn.f[4] - dt);
        if (h.kit.dyn.f[4] <= 0) h.kit.dyn.f[2] = 0.40;
    }
    if (h.kit.dyn.f[5] > 0) {
        h.kit.dyn.f[5] = @max(0.0, h.kit.dyn.f[5] - dt);
        if (h.kit.dyn.f[5] <= 0) h.kit.dyn.f[6] = 0.28;
    }
    if (h.kit.dyn.f[6] > 0) {
        h.kit.dyn.f[6] = @max(0.0, h.kit.dyn.f[6] - dt);
    }
    if (h.cast.slot == 3) {
        if (h.kit.dyn.f[3] <= 0) {
            h.kit.dyn.f[3] = 1.0;
            const center = g.nav.snap(clampCastPos(c.posOf(g, e), h.cast.at, r_range));
            g.fx(center, .{ .kind = .telegraph_ring, .dur = @max(h.cast.t, dt), .radius = r_radius, .team = team, .color = style.vfx_pal.blood });
        }
    } else if (h.kit.dyn.f[3] > 0) {
        h.kit.dyn.f[3] = 0;
    }

    if (h.spell.alt_cd[1] > 0) {
        h.kit.dyn.u[3] = if (h.spell.alt_cd[1] > w_dur - 0.12) 1 else 2;
        if (h.spell.alt_cd[2] <= 0 and h.kit.dyn.u[2] < 4) {
            h.kit.dyn.u[2] += 1;
            h.spell.alt_cd[2] = 0.5;
            const pos = c.posOf(g, e);
            const u = g.w.get(e, .unit);
            const st = g.w.get(e, .stats);
            if (u != null and st != null) {
                const lv: f32 = @floatFromInt(h.level -| 1);
                const base_hp = def.base.hp + def.per.hp * lv;
                const bonus_hp = @max(0.0, st.?.hp - base_hp);
                const rank_i: f32 = @floatFromInt(@max(@as(u8, 1), h.kit.dyn.u[1]) - 1);
                const dmg = 20.0 + 13.75 * rank_i + 0.0375 * bonus_hp;
                const hits = effect.queryCircle(g, e, u.?.team, pos, w_radius, .{});
                const cnt = c.strikeList(g, e, hits, &def.abilities[1], dmg, .slow, 0.6, 0.40);
                if (cnt > 0) {
                    _ = effect.healUnit(g, e, e, dmg * 0.30 * @as(f32, @floatFromInt(cnt)));
                }
            }
        }
    } else if (h.kit.dyn.u[1] != 0) {
        h.kit.dyn.u[1] = 0;
        h.kit.dyn.u[2] = 0;
        h.kit.dyn.u[3] = 0;
        g.fields.clearSlot(g, e, 1);
        g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = w_radius * 0.5, .a = &def.abilities[1], .src = e, .variant = 1 } });
    }

    if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 2) {
        h.kit.dyn.f[1] = std.math.clamp(e_charge_dur - h.kit.dyn.channel.t, 0.01, e_charge_dur);
        const cur_pos = c.posOf(g, e);
        var fq = g.w.query(&.{ .fx, .pos });
        while (fq.next()) |fr| {
            const fx_c = fr.get(.fx);
            if (fx_c.kind == .telegraph_ring and fx_c.radius == e_radius and fx_c.team == team) {
                fr.get(.pos).p = cur_pos;
                fr.get(.pos).prev = cur_pos;
            }
        }
        if (g.w.get(e, .health)) |hp| {
            const drain = hp.max * 0.06 * dt / e_charge_dur;
            hp.hp = @max(1.0, hp.hp - drain);
        }
    }

    var healed_hero = false;
    var min_r_flight: f32 = 99.0;
    const my_pos = c.posOf(g, e);
    for (&g.fields.list) |*f| {
        if (f.kind != .ground_zone or f.tag != tag_r_plague or !f.owner.eql(e) or f.left <= 0) continue;
        if (f.left <= dt + 1e-4) {
            if (g.aliveUnit(f.target) != null) {
                const tp = c.posOf(g, f.target);
                g.hit(.{ .src = e, .dst = f.target, .amount = f.dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = def.abilities[3].style });
                const heal_mult: f32 = if (f.hp_ticks > 0) blk: {
                    if (!healed_hero) {
                        healed_hero = true;
                        break :blk 1.0;
                    }
                    break :blk 0.5;
                } else 0.4;
                _ = effect.healUnit(g, e, e, f.dmg * heal_mult);
                g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = 150, .a = &def.abilities[3], .src = e, .variant = 1 } });
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = team,
                    .start = tp,
                    .target = e,
                    .speed = 1850,
                    .dmg = 0,
                    .dtype = .magic,
                    .flags = .{},
                    .ability = &def.abilities[3],
                    .color = style.vfx_pal.blood,
                    .size = 34,
                    .blockable = false,
                    .reflectable = false,
                    .no_collide = true,
                    .curve = 45,
                    .vfx_slot = 3,
                    .vfx_variant = 0,
                });
                const flight_t = @max(dt, tp.dist(my_pos) / 1850.0);
                if (flight_t < min_r_flight) min_r_flight = flight_t;
            }
            f.* = .{};
        }
    }
    if (min_r_flight < 90.0) {
        h.kit.dyn.f[4] = min_r_flight;
    }
}

fn releaseE(g: *Game, e: Entity, h: *comp.Hero) void {
    const ch = h.kit.dyn.channel;
    const charge = if (ch.dur > 0) std.math.clamp(1.0 - ch.t / ch.dur, 0.0, 1.0) else 1.0;
    h.kit.dyn.channel = .{};
    h.kit.dyn.f[1] = 0;
    const team = c.teamOf(g, e);
    killE_Telegraph(g, team);
    const rank = @max(1, h.rank[2]);
    const st = g.w.get(e, .stats).?.*;
    h.cd[2] = def.abilities[2].cooldown(rank, st);
    h.cd_max[2] = h.cd[2];
    const rank_i: f32 = @floatFromInt(rank - 1);
    const base_d = 30.0 + 15.0 * rank_i;
    const dmg = base_d * (1.0 + charge) + st.hp * (0.015 + 0.045 * charge) + st.ap * (0.35 + 0.45 * charge);
    const slow_amt = 0.40 + 0.05 * rank_i;
    const slow_dur: f32 = if (charge >= 0.5) 1.0 else 0.0;
    const pos = c.posOf(g, e);
    const ev_var: u8 = if (charge >= 0.5) 1 else 0;
    _ = c.circleHit(g, e, pos, e_radius, &def.abilities[2], dmg, if (slow_dur > 0) .slow else .none, slow_dur, slow_amt, .{});
    g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = e_radius, .a = &def.abilities[2], .src = e, .variant = ev_var } });
    const bolt_count: usize = 12;
    for (0..bolt_count) |bi| {
        const ang = @as(f32, @floatFromInt(bi)) / @as(f32, @floatFromInt(bolt_count)) * std.math.tau;
        const dir_v = Vec2.fromAngle(ang);
        _ = c.projectile.spawnLinear(g, .{
            .src = e,
            .team = team,
            .start = pos.add(dir_v.mul(45)),
            .dir = dir_v,
            .speed = 2100,
            .range = e_radius - 45,
            .width = 45,
            .dmg = 0,
            .dtype = .magic,
            .flags = .{},
            .pierce = true,
            .ability = &def.abilities[2],
            .color = style.vfx_pal.blood,
            .size = 42,
            .blockable = false,
            .reflectable = false,
            .no_collide = true,
            .vfx_slot = 2,
            .vfx_variant = ev_var,
        });
    }
}

fn findTargetNearCursor(g: *Game, src: Entity, cursor: Vec2, cast_range: f32) Entity {
    const pos = c.posOf(g, src);
    const team = c.teamOf(g, src);
    var best: Entity = .none;
    var best_d: f32 = std.math.floatMax(f32);
    var q = g.w.query(&.{ .unit, .pos, .health });
    while (q.next()) |r| {
        const u = r.get(.unit);
        if (u.kind.structure() or !g.targetable(r.e, team)) continue;
        if (c.kits.realmIsolated(g, src, r.e)) continue;
        const tp = r.get(.pos).p;
        if (tp.dist(pos) - u.radius > cast_range) continue;
        const cd = tp.dist(cursor);
        if (cd < best_d) {
            best_d = cd;
            best = r.e;
        }
    }
    return best;
}

fn clampCastPos(pos: Vec2, cursor: Vec2, range: f32) Vec2 {
    const d = cursor.sub(pos);
    const l = d.len();
    return if (l <= range) cursor else pos.add(d.mul(range / l));
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    switch (ctx.slot) {
        0 => {
            const tgt = findTargetNearCursor(g, e, ctx.cursor, q_range);
            if (tgt.isNone()) return;
            const rank_i: f32 = @floatFromInt(ctx.spell.rank -| 1);
            const rush = h.kit.dyn.u[0] >= 2;
            const variant: u8 = if (rush) 1 else 0;
            const dmg = if (rush) ctx.dmg * 1.85 else ctx.dmg;
            g.hit(.{ .src = e, .dst = tgt, .amount = dmg, .dtype = .magic, .flags = .{ .ability = true }, .style = ctx.spell.def.style, .variant = variant });

            var heal = 20.0 + 5.0 * rank_i + 0.35 * ctx.stats.ap;
            if (rush) {
                h.kit.dyn.u[0] = 0;
                h.spell.alt_cd[0] = 0;
                if (g.w.get(e, .health)) |hp| {
                    const miss = @max(0.0, hp.max - hp.hp);
                    var bonus_heal = effect.levelLerp(h.level, 30, 200) + miss * (0.05 + 0.04 * (ctx.stats.ap / 100.0));
                    if (g.w.get(tgt, .unit)) |tu| if (tu.kind != .hero) {
                        bonus_heal *= 0.35;
                    };
                    heal += bonus_heal;
                }
            } else {
                h.kit.dyn.u[0] += 1;
                if (h.kit.dyn.u[0] >= 2) {
                    h.spell.alt_cd[0] = 2.5;
                    if (g.w.get(e, .buffs)) |b| {
                        b.add(.{ .kind = .ms, .value = 0.10, .time = 2.5 });
                    }
                }
            }
            _ = effect.healUnit(g, e, e, heal);
            const tgt_pos = c.posOf(g, tgt);
            g.emit(.{ .area = .{ .p = tgt_pos, .dir = tgt_pos.sub(pos).angle(), .radius = if (rush) 115 else 85, .a = ctx.spell.def, .src = e, .variant = variant } });
            const curves = [_]f32{ -115, 25, 115 };
            const spd: f32 = if (rush) 1250 else 1100;
            h.kit.dyn.f[5] = @max(dt, tgt_pos.dist(pos) / spd);
            for (curves) |cv| {
                _ = c.projectile.spawnHoming(g, .{
                    .src = e,
                    .team = team,
                    .start = tgt_pos,
                    .target = e,
                    .speed = spd,
                    .dmg = 0,
                    .dtype = .magic,
                    .flags = .{},
                    .ability = ctx.spell.def,
                    .color = style.vfx_pal.blood,
                    .size = if (rush) 36 else 28,
                    .blockable = false,
                    .reflectable = false,
                    .no_collide = true,
                    .curve = cv,
                    .vfx_slot = 0,
                    .vfx_variant = variant,
                });
            }
        },
        1 => {
            if (g.w.get(e, .health)) |hp| {
                hp.hp = @max(1.0, hp.hp - hp.hp * 0.15);
            }
            h.spell.alt_cd[1] = w_dur;
            h.spell.alt_cd[2] = 0;
            h.kit.dyn.u[1] = ctx.spell.rank;
            h.kit.dyn.u[2] = 0;
            h.kit.dyn.u[3] = 1;
            g.fields.clearSlot(g, e, 1);
            if (g.fields.spawnGroundZone(e, team, pos, w_radius, w_dur, 0, 0, .magic)) |idx| {
                g.fields.list[idx].slot = 1;
                g.fields.list[idx].follow_owner = true;
            }
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = w_radius, .a = ctx.spell.def, .src = e, .variant = 0 } });
            if (g.w.get(e, .buffs)) |b| {
                b.add(.{ .kind = .ms, .value = 0.30, .time = 1.0, .dur = 1.0 });
            }
        },
        2 => {
            if (g.w.get(e, .health)) |hp| {
                hp.hp = @max(1.0, hp.hp - hp.max * 0.02);
            }
            c.startChannel(h, 2, e_charge_dur, ctx.cursor, .none, true);
            h.cd[2] = 0;
            h.kit.dyn.f[1] = 0.01;
            g.fx(pos, .{ .kind = .telegraph_ring, .dur = e_charge_dur, .radius = e_radius, .team = team, .color = style.vfx_pal.blood });
        },
        3 => {
            const center = g.nav.snap(clampCastPos(pos, ctx.cursor, r_range));
            const hits = effect.queryCircle(g, e, team, center, r_radius, .{});
            for (hits.slice()) |dst| {
                if (g.fields.spawnGroundZone(e, team, c.posOf(g, dst), r_radius, r_dur + dt, 0, ctx.dmg, .magic)) |idx| {
                    const f = &g.fields.list[idx];
                    f.tag = tag_r_plague;
                    f.slot = 3;
                    f.no_vfx = true;
                    f.target = dst;
                    f.hp_ticks = if (g.w.get(dst, .unit)) |tu| (if (tu.kind == .hero) 1 else 0) else 0;
                }
                if (g.w.get(dst, .buffs)) |bf| {
                    bf.add(.{ .kind = .stats, .value = buff_r_plague_tag, .time = r_dur, .dur = r_dur, .src = e });
                }
            }
            g.emit(.{ .area = .{ .p = center, .dir = 0, .radius = r_radius, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        else => {},
    }
}

pub fn aiCombo(g: *Game, e: Entity, h: *comp.Hero, st: *data.Stats, p: Vec2, slot: u8, a: *const data.Ability, tp: Vec2, vel: Vec2, dist: f32, ehp: *const comp.Health) bool {
    if (h.spell.alt_cd[1] > 0) return false;
    const my_hp = g.w.get(e, .health) orelse return false;
    if (slot == 1) {
        if (dist <= w_radius and my_hp.hp < my_hp.max * 0.45) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        }
        return false;
    }
    if (slot == 2) {
        if (h.kit.dyn.channel.active and h.kit.dyn.channel.slot == 2) {
            if (dist <= e_radius * 0.92 and h.kit.dyn.channel.t <= 0.35) {
                g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
                return true;
            }
            return false;
        }
        if (dist <= e_radius * 0.85) {
            g.command(e, .{ .cast = .{ .slot = slot, .at = p } });
            return true;
        }
        return false;
    }
    return c.standardAiCombo(g, e, h, st, p, slot, a, tp, vel, dist, ehp);
}

test "vladimir passive converts AP and bonus HP and Q triggers Crimson Rush" {
    const g = try c.testDuel(.vladimir);
    defer g.destroy();
    const p = g.player;
    const h = g.w.get(p, .hero).?;

    const st_before = g.w.get(p, .stats).?.*;
    g.giveGold(p, 5000, null);
    g.command(p, .{ .buy = .rabadons });
    g.command(p, .{ .buy = .ruby_crystal });
    g.tick();
    const st_after = g.w.get(p, .stats).?.*;
    try std.testing.expect(st_after.hp > st_before.hp + 150.0 + 130.0 * 1.5);
    try std.testing.expect(st_after.ap > st_before.ap + 130.0);

    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.tick();

    const p_hp = g.w.get(p, .health).?;
    p_hp.hp = p_hp.max * 0.5;
    const foe_hp = g.w.get(foe, .health).?;
    const foe_before = foe_hp.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.4);
    try std.testing.expect(foe_hp.hp < foe_before);
    try std.testing.expectEqual(@as(u8, 1), h.kit.dyn.u[0]);

    h.cd[0] = 0;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.4);
    try std.testing.expectEqual(@as(u8, 2), h.kit.dyn.u[0]);

    h.cd[0] = 0;
    const p_hp_before_rush = p_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6750, .y = 7000 } } });
    c.runSim(g, 0.4);
    try std.testing.expectEqual(@as(u8, 0), h.kit.dyn.u[0]);
    try std.testing.expect(p_hp.hp > p_hp_before_rush);
}

test "vladimir W untargetable, E charge/recast, and R amplifies + detonates" {
    const g = try c.testDuel(.vladimir);
    defer g.destroy();
    const p = g.player;
    const h = g.w.get(p, .hero).?;

    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6600, .y = 7000 });
    g.tick();

    const foe_hp = g.w.get(foe, .health).?;
    const hp_before_w = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6400, .y = 7000 } } });
    c.runSim(g, 0.5);
    try std.testing.expect(untargetable(h));
    try std.testing.expect(foe_hp.hp < hp_before_w);
    var saw_w_field = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(p) and f.left > 0) saw_w_field = true;
    }
    try std.testing.expect(saw_w_field);
    c.runSim(g, 1.7);
    try std.testing.expect(!untargetable(h));
    var w_field_left = false;
    for (g.fields.list) |f| {
        if (f.kind == .ground_zone and f.slot == 1 and f.owner.eql(p) and f.left > 0) w_field_left = true;
    }
    try std.testing.expect(!w_field_left);

    const hp_before_e = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 0.6);
    var saw_e_tele = false;
    var fq_e = g.w.query(&.{.fx});
    while (fq_e.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == e_radius) saw_e_tele = true;
    }
    try std.testing.expect(saw_e_tele);
    g.command(p, .{ .cast = .{ .slot = 2, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 0.4);
    try std.testing.expect(foe_hp.hp < hp_before_e);

    const hp_before_r = foe_hp.hp;
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 6600, .y = 7000 } } });
    c.runSim(g, 0.1);
    var saw_r_tele = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |fr| {
        if (fr.get(.fx).kind == .telegraph_ring and fr.get(.fx).radius == r_radius) saw_r_tele = true;
    }
    try std.testing.expect(saw_r_tele);
    c.runSim(g, 0.3);
    try std.testing.expect(isPlagued(g, p, foe));
    var saw_r_mark = false;
    if (g.w.get(foe, .buffs)) |bf| {
        for (bf.list) |bx| {
            if (bx.kind == .stats and bx.src.eql(p) and bx.value == buff_r_plague_tag) saw_r_mark = true;
        }
    }
    try std.testing.expect(saw_r_mark);
    c.runSim(g, 4.1);
    try std.testing.expect(foe_hp.hp < hp_before_r - 100.0);
}
