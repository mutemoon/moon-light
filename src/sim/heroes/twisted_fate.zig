//! Twisted Fate (崔斯特) — The Card Master.
const c = @import("common.zig");
const std = c.std;
const Vec2 = c.Vec2;
const Game = c.Game;
const Entity = c.Entity;

const w_window_sec: f32 = 6.0;
const w_cycle_sec: f32 = 0.5;
const red_card_radius: f32 = 250.0;
const red_card_slow_dur: f32 = 2.5;
const q_spread_rad: f32 = 0.35;
const q_proj_speed: f32 = 1000.0;
const q_proj_width: f32 = 45.0;
const r_channel_sec: f32 = 1.5;
const r_gate_radius: f32 = 120.0;
const destiny_mark_val: f32 = 742.0;

const Card = enum(u8) { none = 0, blue = 1, red = 2, gold = 3 };

pub const def = c.data.HeroDef{
    .name = "崔斯特",
    .title = "卡牌大师",
    .role = "法师 · 射手",
    .lore = "游走于月光牌局间的秘术赌徒，以命运骰与三色魔牌掌控战局。",
    .passive = .{ "命运骰", "击杀敌人时额外获得 1–6 金币加成。" },
    .base = .{
        .hp = 604,
        .mp = 333,
        .hp_regen = 1.1,
        .mp_regen = 1.6,
        .ad = 52,
        .armor = 21,
        .mr = 30,
        .attack_speed = 0.651,
        .ms = 330,
        .range = 525,
    },
    .per = .{
        .hp = 108,
        .mp = 39,
        .hp_regen = 0.12,
        .mp_regen = 0.16,
        .ad = 3.3,
        .armor = 4.35,
        .mr = 1.3,
        .as_pct = 0.03,
    },
    .projectile_speed = 1500,
    .visual_base = .fiora,
    .skill_order = .{ 0, 1, 2 },
    .build = &.{ .dorans_ring, .ionian_boots, .zhonyas, .rabadons, .void_staff, .liandrys },
    .abilities = .{
        .{
            .name = "万能牌",
            .desc = "向目标方向投掷三张扇形穿透卡牌，造成 60/105/150/195/240 (+50% 额外AD)(+85% AP) 魔法伤害。",
            .kind = .special,
            .style = .bolt_magic,
            .cd = 6.0,
            .cd_per = 0.25,
            .mana = 60,
            .dmg = 60,
            .dmg_per = 45,
            .ap = 0.85,
            .dtype = .magic,
            .range = 1450,
            .radius = q_proj_width,
            .speed = q_proj_speed,
            .pierce = true,
            .windup = 0.25,
            .recover = 0.15,
        },
        .{
            .name = "选牌",
            .desc = "在蓝/红/金牌间轮换并再次施放锁定，强化下次普攻：蓝牌回蓝、红牌范围减速、金牌眩晕。",
            .kind = .special,
            .style = .buff_shield,
            .cd = 6.0,
            .mana = 50,
            .dmg = 40,
            .dmg_per = 20,
            .ad = 1.0,
            .ap = 1.0,
            .dtype = .magic,
            .range = 325,
            .radius = red_card_radius,
            .windup = 0,
            .recover = 0,
        },
        .{
            .name = "叠加",
            .desc = "被动：获得 15–55% 攻速；每叠满 3 层，下次普攻附加 65–165 (+20% 额外AD)(+40% AP) 魔法伤害。",
            .kind = .self_buff,
            .style = .buff_haste,
            .cd = 0,
            .mana = 0,
            .dmg = 65,
            .dmg_per = 25,
            .ap = 0.40,
            .dtype = .magic,
        },
        .{
            .name = "命运",
            .desc = "显形所有敌方英雄 6/8/10 秒，并可再次施放经 1.5 秒引导传送至全图目标位置。",
            .kind = .special,
            .style = .ult_control,
            .cd = 170,
            .cd_per = 30,
            .mana = 100,
            .range = 20000,
            .radius = 5500,
            .windup = 0,
            .recover = 0,
        },
    },
};

fn ticksFromSec(sec: f32) u16 {
    return @max(1, @as(u16, @intFromFloat(@round(sec / c.dt))));
}

fn wState(h: *const c.comp.Hero) u8 {
    return @intCast(c.dynConst(h).u[0] & 3);
}

fn wCard(h: *const c.comp.Hero) Card {
    return @enumFromInt(@as(u8, @intCast((c.dynConst(h).u[0] >> 2) & 3)));
}

fn setW(h: *c.comp.Hero, state: u8, card: Card) void {
    const packed_val: u8 = (state & 3) | ((@intFromEnum(card) & 3) << 2);
    c.dyn(h).u[0] = packed_val;
}

fn getTimer(d: *const c.kits.DynState, lo_idx: usize, hi_idx: usize) u16 {
    return @as(u16, @intCast(d.u[lo_idx])) + @as(u16, @intCast(d.u[hi_idx])) * 100;
}

fn setTimer(d: *c.kits.DynState, lo_idx: usize, hi_idx: usize, ticks: u16) void {
    const capped = @min(ticks, 9999);
    d.u[lo_idx] = @intCast(capped % 100);
    d.u[hi_idx] = @intCast(capped / 100);
}

fn bonusAd(h: *const c.comp.Hero, st: c.data.Stats) f32 {
    const d = c.data.hero(h.kind);
    const base_ad = d.base.ad + d.per.ad * @as(f32, @floatFromInt(h.level -| 1));
    return @max(0.0, st.ad - base_ad);
}

fn wCardMagicDmg(card: Card, rank: u8, st: c.data.Stats) f32 {
    const r = @as(f32, @floatFromInt(@max(1, rank) - 1));
    return switch (card) {
        .blue => (40.0 + 20.0 * r) + st.ap * 1.0,
        .red => (30.0 + 15.0 * r) + st.ap * 0.7,
        .gold => (15.0 + 7.5 * r) + st.ap * 0.5,
        .none => 0,
    };
}

fn wCardManaRestore(rank: u8) f32 {
    return 70.0 + 20.0 * @as(f32, @floatFromInt(@max(1, rank) - 1));
}

fn wCardSlow(rank: u8) f32 {
    return 0.30 + 0.05 * @as(f32, @floatFromInt(@max(1, rank) - 1));
}

fn wCardStun(rank: u8) f32 {
    return 1.0 + 0.25 * @as(f32, @floatFromInt(@max(1, rank) - 1));
}

fn revealEnemyHeroes(g: *Game, caster: Entity, team: u8, dur: f32, emit_cast_eye: bool) void {
    const foe_team: u8 = 1 - team;
    for (g.heroes[foe_team]) |fe| {
        if (g.aliveUnit(fe)) |u| {
            u.reveal = @max(u.reveal, dur);
            if (g.w.get(fe, .buffs)) |bf| {
                var found = false;
                for (&bf.list) |*bx| {
                    if (bx.kind == .stats and bx.src.eql(caster) and @abs(bx.value - destiny_mark_val) < 0.02) {
                        bx.time = @max(bx.time, dur);
                        bx.dur = @max(bx.dur, dur);
                        found = true;
                        break;
                    }
                }
                if (!found) {
                    bf.add(.{ .kind = .stats, .value = destiny_mark_val, .time = dur, .dur = dur, .src = caster });
                }
            }
            if (emit_cast_eye) {
                g.emit(.{ .area = .{ .p = c.posOf(g, fe), .dir = 0, .radius = 110, .a = &def.abilities[3], .src = caster, .variant = 1 } });
            }
        }
    }
}

fn clearDestinyMarks(g: *Game, caster: Entity, team: u8) void {
    const foe_team: u8 = 1 - team;
    for (g.heroes[foe_team]) |fe| {
        if (g.w.get(fe, .buffs)) |bf| {
            var changed = false;
            for (&bf.list) |*bx| {
                if (bx.kind == .stats and bx.src.eql(caster) and @abs(bx.value - destiny_mark_val) < 0.02) {
                    bx.* = .{};
                    changed = true;
                }
            }
            if (changed) bf.settle();
        }
    }
}

pub fn manaCost(h: *const c.comp.Hero, slot: u8) f32 {
    const r = @as(f32, @floatFromInt(@max(1, h.rank[@min(slot, 3)]) - 1));
    return switch (slot) {
        0 => 60.0 + 10.0 * r,
        1 => if (wState(h) == 1) 0 else 50.0 + 5.0 * r,
        2 => 0,
        3 => if (c.dynConst(h).u[5] != 0) 0 else 100.0,
        else => 0,
    };
}

pub fn stats(h: *const c.comp.Hero, s: *c.data.Stats) void {
    if (h.rank[2] == 0) return;
    const as_table = [5]f32{ 0.15, 0.25, 0.35, 0.45, 0.55 };
    s.as_pct += as_table[c.rankIdx(h.rank[2], 5)];
}

pub fn canCast(g: *Game, e: Entity, h: *const c.comp.Hero, slot: u8, cursor: ?Vec2) bool {
    _ = g;
    _ = e;
    _ = cursor;
    return switch (slot) {
        1 => wState(h) != 2,
        2 => false,
        3 => c.dynConst(h).u[5] <= 1,
        else => true,
    };
}

pub fn empoweredAttack(h: *const c.comp.Hero) bool {
    return wState(h) == 2 or (h.rank[2] > 0 and c.dynConst(h).u[4] >= 3);
}

pub fn modifyBasicAttack(g: *Game, e: Entity, h: *c.comp.Hero, target: Entity) c.kit_api.BasicAttackMod {
    _ = target;
    const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
    var mod: c.kit_api.BasicAttackMod = .{};
    if (wState(h) == 2) {
        const card = wCard(h);
        mod.magic_bonus += wCardMagicDmg(card, @max(1, h.rank[1]), st);
        mod.hit_style = .buff_shield;
        mod.vfx_slot = 1;
        mod.vfx_variant = @intFromEnum(card);
    }
    if (h.rank[2] > 0 and c.dynConst(h).u[4] >= 3) {
        const er = @as(f32, @floatFromInt(h.rank[2] - 1));
        mod.magic_bonus += (65.0 + 25.0 * er) + 0.20 * bonusAd(h, st) + 0.40 * st.ap;
        if (mod.vfx_slot == 255) {
            mod.vfx_slot = 2;
            mod.hit_style = .buff_haste;
        }
    }
    if (mod.vfx_slot == 255) {
        mod.vfx_slot = 2;
        mod.vfx_variant = 1;
    }
    return mod;
}

pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    const d = c.dyn(h);

    if (wState(h) == 2) {
        const card = wCard(h);
        const wr = @max(1, h.rank[1]);
        const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
        setW(h, 0, .none);
        setTimer(d, 1, 2, 0);
        d.u[3] = 0;

        switch (card) {
            .blue => {
                h.mp = @min(st.mp, h.mp + wCardManaRestore(wr));
                g.emit(.{ .area = .{ .p = c.posOf(g, e), .dir = 0, .radius = 90, .a = &def.abilities[1], .src = e, .variant = 1 } });
            },
            .red => {
                const tp = c.posOf(g, target);
                const team = c.teamOf(g, e);
                const splash = st.ad + wCardMagicDmg(.red, wr, st);
                const slow_amt = wCardSlow(wr);
                const targets = c.effect.queryCircle(g, e, team, tp, red_card_radius, .{});
                for (targets.slice()) |dst| {
                    _ = c.effect.applyCc(g, e, dst, .slow, red_card_slow_dur, slow_amt);
                    if (!dst.eql(target)) {
                        g.hit(.{ .src = e, .dst = dst, .amount = splash, .dtype = .magic, .flags = .{ .ability = true }, .style = .buff_shield, .variant = 2 });
                    }
                }
                g.emit(.{ .area = .{ .p = tp, .dir = 0, .radius = red_card_radius, .a = &def.abilities[1], .src = e, .variant = 2 } });
            },
            .gold => {
                _ = c.effect.applyCc(g, e, target, .stun, wCardStun(wr), 0);
                g.emit(.{ .area = .{ .p = c.posOf(g, target), .dir = 0, .radius = 95, .a = &def.abilities[1], .src = e, .variant = 3 } });
            },
            .none => {},
        }
    }

    if (h.rank[2] > 0) {
        if (d.u[4] >= 3) {
            d.u[4] = 0;
        } else {
            d.u[4] += 1;
        }
    }
}

pub fn onKill(g: *Game, killer: Entity, kh: *c.comp.Hero, victim: Entity, victim_kind: c.data.UnitKind) void {
    _ = kh;
    _ = victim_kind;
    // Loaded Dice: weighted toward 6 while staying within 1..6.
    const r = g.prng.random().intRangeAtMost(u8, 0, 9);
    const bonus: u8 = if (r >= 5) 6 else r + 1;
    g.giveGold(killer, @floatFromInt(bonus), c.posOf(g, victim));
}

pub fn special(ctx: c.kit_api.CastCtx) void {
    const d = c.dyn(ctx.h);
    const pos = c.posOf(ctx.g, ctx.e);
    const team = c.teamOf(ctx.g, ctx.e);

    switch (ctx.slot) {
        0 => {
            // Q - Wild Cards: 3 piercing cards in a fan (1 blue + 2 red).
            const r = @as(f32, @floatFromInt(@max(1, ctx.spell.rank) - 1));
            const dmg = 60.0 + 45.0 * r + 0.50 * bonusAd(ctx.h, ctx.stats) + 0.85 * ctx.stats.ap;
            const base_angle = c.dirTo(pos, ctx.cursor).angle();
            const rad: f32 = if (ctx.g.w.get(ctx.e, .unit)) |u| u.radius else 0;
            const angles = [3]f32{ base_angle - q_spread_rad, base_angle, base_angle + q_spread_rad };
            const variants = [3]u8{ 1, 2, 2 };
            for (angles, variants) |ang, v| {
                const dir = Vec2.fromAngle(ang);
                _ = c.projectile.spawnLinear(ctx.g, .{
                    .src = ctx.e,
                    .team = team,
                    .start = pos.add(dir.mul(rad)),
                    .dir = dir,
                    .speed = q_proj_speed,
                    .range = ctx.spell.def.range,
                    .width = q_proj_width,
                    .dmg = dmg,
                    .dtype = .magic,
                    .flags = .{ .ability = true },
                    .pierce = true,
                    .ability = ctx.spell.def,
                    .color = ctx.spell.def.color,
                    .vfx_variant = v,
                });
            }
            ctx.g.emit(.{ .area = .{ .p = pos, .dir = base_angle, .radius = 110, .a = ctx.spell.def, .src = ctx.e, .variant = 1 } });
        },
        1 => {
            // W - Pick a Card: 1st cast starts cycling, 2nd cast locks current card.
            if (wState(ctx.h) == 0) {
                setW(ctx.h, 1, .blue);
                setTimer(d, 1, 2, ticksFromSec(w_window_sec));
                d.u[3] = 0;
                ctx.h.cd[1] = 0;
            } else if (wState(ctx.h) == 1) {
                const locked = if (wCard(ctx.h) == .none) Card.blue else wCard(ctx.h);
                setW(ctx.h, 2, locked);
                setTimer(d, 1, 2, ticksFromSec(w_window_sec));
                d.u[3] = 0;
                const cd_val = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
                ctx.h.cd[1] = cd_val;
                ctx.h.cd_max[1] = @max(0.1, cd_val);
                ctx.g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = 80, .a = ctx.spell.def, .src = ctx.e, .variant = @as(u8, 10) + @intFromEnum(locked) } });
            }
        },
        3 => {
            // R - Destiny / Gate: 1st cast reveals all enemy heroes; 2nd cast channels 1.5s teleport.
            if (d.u[5] == 0) {
                const dur = 6.0 + 2.0 * @as(f32, @floatFromInt(@max(1, ctx.spell.rank) - 1));
                d.u[5] = 1;
                setTimer(d, 6, 7, ticksFromSec(dur));
                revealEnemyHeroes(ctx.g, ctx.e, team, dur, true);
                ctx.h.cd[3] = 0;
            } else if (d.u[5] == 1) {
                d.u[5] = 2;
                const cd_val = ctx.spell.def.cooldown(ctx.spell.rank, ctx.stats);
                ctx.h.cd[3] = cd_val;
                ctx.h.cd_max[3] = @max(0.1, cd_val);
                const dst = ctx.g.nav.snap(ctx.cursor);
                ctx.g.fields.clearSlot(ctx.g, ctx.e, 3);
                if (ctx.g.fields.spawnGroundZone(ctx.e, team, dst, r_gate_radius, r_channel_sec, 0, 0, .magic)) |zi| {
                    ctx.g.fields.list[zi].slot = 3;
                    ctx.g.fields.list[zi].dir = c.dirTo(pos, dst).angle();
                }
                ctx.g.fx(dst, .{ .kind = .telegraph_ring, .dur = r_channel_sec, .radius = r_gate_radius, .team = team, .color = ctx.spell.def.color });
                c.startChannel(ctx.h, 3, r_channel_sec, dst, .none, false);
            }
        },
        else => {},
    }
}

pub fn onChannelEnd(g: *Game, e: Entity, h: *c.comp.Hero, slot: u8, cursor: Vec2, target: Entity) void {
    _ = target;
    if (slot != 3) return;
    const d = c.dyn(h);
    if (d.u[5] != 2) return;
    g.fields.clearSlot(g, e, 3);
    d.u[5] = if (getTimer(d, 6, 7) > 0) 3 else 0;
    const old_pos = c.posOf(g, e);
    const face = if (g.w.get(e, .pos)) |p| p.face else 0;
    const dst = g.nav.snap(cursor);
    g.emit(.{ .area = .{ .p = old_pos, .dir = face, .radius = r_gate_radius, .a = &def.abilities[3], .src = e, .variant = 2 } });
    g.teleport(e, dst);
    g.emit(.{ .area = .{ .p = dst, .dir = face, .radius = r_gate_radius + 20, .a = &def.abilities[3], .src = e, .variant = 3 } });
}

pub fn tick(g: *Game, e: Entity, h: *c.comp.Hero) void {
    const d = c.dyn(h);
    const team = c.teamOf(g, e);

    // Emit Q windup fan telegraphs once per cast.
    if (h.cast.slot == 0 and h.cast.t > 0) {
        if (d.f[0] == 0) {
            d.f[0] = 1;
            const pos = c.posOf(g, e);
            const base_angle = c.dirTo(pos, h.cast.at).angle();
            const q_range = def.abilities[0].range;
            const angles = [3]f32{ base_angle - q_spread_rad, base_angle, base_angle + q_spread_rad };
            for (angles) |ang| {
                const dir = Vec2.fromAngle(ang);
                g.fx(pos, .{
                    .kind = .telegraph_rect,
                    .dur = h.cast.t,
                    .radius = q_range,
                    .width = q_proj_width,
                    .dir = ang,
                    .to = pos.add(dir.mul(q_range)),
                    .team = team,
                    .color = def.abilities[0].color,
                });
            }
        }
    } else {
        d.f[0] = 0;
    }

    const ws = wState(h);
    if (ws != 0) {
        var wt = getTimer(d, 1, 2);
        if (wt > 0) wt -= 1;
        setTimer(d, 1, 2, wt);

        if (ws == 1) {
            const cycle_ticks: u8 = @intCast(@min(250, ticksFromSec(w_cycle_sec)));
            d.u[3] += 1;
            if (d.u[3] >= cycle_ticks) {
                d.u[3] = 0;
                const next_card: Card = switch (wCard(h)) {
                    .blue => .red,
                    .red => .gold,
                    .gold, .none => .blue,
                };
                setW(h, 1, next_card);
            }
            if (wt == 0) {
                setW(h, 0, .none);
                d.u[3] = 0;
                const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
                const cd_val = def.abilities[1].cooldown(@max(1, h.rank[1]), st);
                h.cd[1] = cd_val;
                h.cd_max[1] = @max(0.1, cd_val);
            }
        } else if (ws == 2 and wt == 0) {
            setW(h, 0, .none);
            d.u[3] = 0;
        }
    }

    if (d.u[5] != 0) {
        if (d.u[5] == 2 and !d.channel.active) {
            // Channel was interrupted before completion.
            g.fields.clearSlot(g, e, 3);
            d.u[5] = if (getTimer(d, 6, 7) > 0) 3 else 0;
        }
        var rt = getTimer(d, 6, 7);
        if (rt > 0) {
            rt -= 1;
            setTimer(d, 6, 7, rt);
            revealEnemyHeroes(g, e, team, c.dt * 2.0, false);
        }
        if (rt == 0 and d.u[5] != 2) {
            if (d.u[5] == 1) {
                const st = if (g.w.get(e, .stats)) |s| s.* else c.data.Stats{};
                const cd_val = def.abilities[3].cooldown(@max(1, h.rank[3]), st);
                h.cd[3] = cd_val;
                h.cd_max[3] = @max(0.1, cd_val);
            }
            clearDestinyMarks(g, e, team);
            d.u[5] = 0;
        }
    }
}

pub fn aiCombo(ctx: c.kit_api.AiCtx) bool {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const st = ctx.st;
    const tp = ctx.tp;
    const dist = ctx.dist;
    switch (ctx.slot) {
        0 => if (dist <= ctx.a.range * 0.90) {
            g.command(e, .{ .cast = .{ .slot = 0, .at = tp.add(ctx.vel.mul(0.25)) } });
            return true;
        },
        1 => {
            const ws = wState(h);
            if (ws == 0 and dist <= st.range + 150) {
                g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
                return true;
            }
            if (ws == 1 and dist <= st.range + 180) {
                const card = wCard(h);
                const want_blue = h.mp < st.mp * 0.35 and card == .blue;
                if (card == .gold or want_blue) {
                    g.command(e, .{ .cast = .{ .slot = 1, .at = tp } });
                    return true;
                }
            }
        },
        3 => {
            const rs = c.dynConst(h).u[5];
            if (rs == 0 and dist > 1400 and dist <= 4500 and ctx.ehp.hp < ctx.ehp.max * 0.65) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                return true;
            }
            if (rs == 1 and dist > 1100 and dist <= 4500) {
                g.command(e, .{ .cast = .{ .slot = 3, .at = tp } });
                return true;
            }
        },
        else => {},
    }
    return false;
}

test "twisted fate Q wild cards and E stacked deck" {
    const g = try c.testDuel(.twisted_fate);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 6700, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const foe_hp = g.w.get(foe, .health).?;
    const before_hp = foe_hp.hp;

    g.command(p, .{ .cast = .{ .slot = 0, .at = .{ .x = 6700, .y = 7000 } } });
    c.runSim(g, 0.05);
    var saw_q_telegraph = false;
    var fq_q = g.w.query(&.{.fx});
    while (fq_q.next()) |r| if (r.get(.fx).kind == .telegraph_rect) {
        saw_q_telegraph = true;
    };
    try std.testing.expect(saw_q_telegraph);

    c.runSim(g, 0.9);
    try std.testing.expect(foe_hp.hp < before_hp);

    // Build 3 E stacks and verify 4th attack deals bonus magic damage and resets stack counter.
    foe_hp.hp = foe_hp.max;
    g.command(p, .{ .attack = foe });
    var safety: usize = 0;
    while (c.dynConst(h).u[4] < 3 and safety < 300) : (safety += 1) g.tick();
    try std.testing.expectEqual(@as(u8, 3), c.dynConst(h).u[4]);
    try std.testing.expect(empoweredAttack(h));

    const hp_before_e = foe_hp.hp;
    safety = 0;
    while (c.dynConst(h).u[4] == 3 and safety < 200) : (safety += 1) g.tick();
    c.runSim(g, 0.35);
    try std.testing.expectEqual(@as(u8, 0), c.dynConst(h).u[4]);
    try std.testing.expect(foe_hp.hp < hp_before_e);
}

test "twisted fate W pick a card gold stun and blue mana restore" {
    const g = try c.testDuel(.twisted_fate);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.teleport(foe, .{ .x = 6650, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    const max_mp = g.w.get(p, .stats).?.mp;
    h.mp = max_mp;

    // Cast W, wait until Gold card is up, lock it, and attack foe.
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6650, .y = 7000 } } });
    var steps: usize = 0;
    while (wCard(h) != .gold and steps < 200) : (steps += 1) g.tick();
    try std.testing.expectEqual(Card.gold, wCard(h));
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6650, .y = 7000 } } });
    g.tick();
    try std.testing.expectEqual(@as(u8, 2), wState(h));

    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.stun));
    try std.testing.expectEqual(@as(u8, 0), wState(h));

    // Wait for W cooldown, lower mana, lock Blue card, and verify mana restore.
    g.command(p, .{ .move = c.posOf(g, p) });
    c.runSim(g, 6.5);
    const foe_hp = g.w.get(foe, .health).?;
    foe_hp.hp = foe_hp.max;
    h.mp = 120;
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6650, .y = 7000 } } });
    g.tick();
    try std.testing.expectEqual(Card.blue, wCard(h));
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6650, .y = 7000 } } });
    g.tick();
    const mp_after_lock = h.mp;
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.8);
    try std.testing.expect(h.mp > mp_after_lock + 80);

    // Wait for W cooldown, lock Red card, and verify AoE slow + area explosion event.
    g.command(p, .{ .move = c.posOf(g, p) });
    c.runSim(g, 6.5);
    foe_hp.hp = foe_hp.max;
    g.events.clearRetainingCapacity();
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6650, .y = 7000 } } });
    steps = 0;
    while (wCard(h) != .red and steps < 200) : (steps += 1) g.tick();
    try std.testing.expectEqual(Card.red, wCard(h));
    g.command(p, .{ .cast = .{ .slot = 1, .at = .{ .x = 6650, .y = 7000 } } });
    g.tick();
    g.command(p, .{ .attack = foe });
    c.runSim(g, 0.8);
    try std.testing.expect(g.w.get(foe, .buffs).?.has(.slow));
    var saw_red_area = false;
    for (g.events.items) |ev| {
        if (ev == .area and ev.area.src.eql(p) and ev.area.variant == 2 and ev.area.radius == red_card_radius) {
            saw_red_area = true;
        }
    }
    try std.testing.expect(saw_red_area);
}

test "twisted fate P loaded dice and R destiny gate teleport" {
    const g = try c.testDuel(.twisted_fate);
    defer g.destroy();
    const p = g.player;
    const foe = g.heroes[1][0];
    g.teleport(foe, .{ .x = 7200, .y = 7000 });
    g.tick();

    const h = g.w.get(p, .hero).?;
    h.mp = g.w.get(p, .stats).?.mp;
    const gold_before = h.gold;
    onKill(g, p, h, foe, .melee);
    try std.testing.expect(h.gold >= gold_before + 1.0 and h.gold <= gold_before + 6.0);

    // R1 Destiny reveals enemy heroes with golden mark, R2 Gate spawns slot 3 field + telegraph and teleports after 1.5s channel.
    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7600, .y = 7200 } } });
    g.tick();
    try std.testing.expectEqual(@as(u8, 1), c.dynConst(h).u[5]);
    try std.testing.expect(g.w.get(foe, .unit).?.reveal > 0);
    var saw_destiny_mark = false;
    for (g.w.get(foe, .buffs).?.list) |bx| {
        if (bx.kind == .stats and bx.src.eql(p) and @abs(bx.value - destiny_mark_val) < 0.02) {
            saw_destiny_mark = true;
        }
    }
    try std.testing.expect(saw_destiny_mark);

    g.command(p, .{ .cast = .{ .slot = 3, .at = .{ .x = 7600, .y = 7200 } } });
    g.tick();
    var saw_r_telegraph = false;
    var fq_r = g.w.query(&.{.fx});
    while (fq_r.next()) |r| if (r.get(.fx).kind == .telegraph_ring and r.get(.fx).radius == r_gate_radius) {
        saw_r_telegraph = true;
    };
    try std.testing.expect(saw_r_telegraph);
    var saw_gate_field = false;
    for (&g.fields.list) |*fl| if (fl.kind == .ground_zone and fl.owner.eql(p) and fl.slot == 3 and fl.left > 0) {
        saw_gate_field = true;
    };
    try std.testing.expect(saw_gate_field);

    c.runSim(g, 1.7);
    const new_pos = c.posOf(g, p);
    try std.testing.expect(new_pos.dist(.{ .x = 7600, .y = 7200 }) < 150);
    var gate_cleared = true;
    for (&g.fields.list) |*fl| if (fl.kind != .none and fl.owner.eql(p) and fl.slot == 3 and fl.left > 0) {
        gate_cleared = false;
    };
    try std.testing.expect(gate_cleared);
}
