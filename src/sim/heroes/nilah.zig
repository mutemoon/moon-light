//! Nilah, The Joy Unending — skirmishing whip fighter with heal/shield amplification, dodge veil, 2-charge dash, and pulling whirlpool ultimate.
const c = @import("common.zig");
const data = c.data;
const comp = c.comp;
const Game = c.Game;
const Entity = c.Entity;
const Vec2 = c.Vec2;
const style = @import("../../style.zig");

const std = c.std;
const effect = c.effect;
const spellbook = c.spellbook;

const f_q_buff: usize = 0; // remaining Q empowered-attack duration (4.0s)
const f_w_buff: usize = 1; // remaining W Jubilant Veil duration (2.25s)
const f_r_t: usize = 2; // remaining R Apotheosis spin duration (1.0s)
const f_r_tick: usize = 3; // accumulator for R 0.25s ticks
const f_r_dmg: usize = 4; // damage dealt to champions during R for final heal scaling
const f_e_dashing: usize = 5; // >0 while E Slipstream dash is active
const f_e_dmg: usize = 6; // stored E dash damage applied as Nilah sweeps enemies

const pt_e_start: usize = 0; // E dash start position
const pt_e_prev: usize = 1; // E dash previous tick position

const u_e_init: usize = 0; // 1 once E charge bank is initialized
const u_e_rank: usize = 1; // last E rank applied to charge recharge
const u_q_rank: usize = 2; // rank of Q when active buff started
const u_w_rank: usize = 3; // rank of W when active veil started
const u_r_rank: usize = 4; // rank of R when cast
const u_r_ticks: usize = 5; // ticks completed in current R (0..4)
const u_w_allies: usize = 6; // bitmask of allied hero slots already touched during W
const u_cast_tele: usize = 7; // windup telegraph state (1=Q, 2=R)

const q_buff_dur: f32 = 4.0;
const q_extra_range: f32 = 125.0;
const q_cone_half_angle: f32 = 0.72;
const w_dur: f32 = 2.25;
const w_ally_dur: f32 = 1.5;
const w_touch_radius: f32 = 150.0;
const r_dur: f32 = 1.0;
const r_tick_interval: f32 = 0.25;
const r_pull_dist: f32 = 240.0;
const passive_share_range: f32 = 1000.0;

pub const def: data.HeroDef = .{
    .name = "Nilah",
    .title = "The Joy Unending",
    .role = "Fighter / Skirmisher",
    .lore = "An ascetic warrior from a distant land who wields the liquid blade of the primal demon of joy.",
    .passive = .{
        "Joy Unending",
        "Amplifies heals and shields for Nilah and nearby allies, and shares bonus XP when slaying lane minions near an ally.",
    },
    .base = .{
        .hp = 570,
        .mp = 350,
        .hp_regen = 4.0,
        .mp_regen = 8.0,
        .ad = 58,
        .armor = 27,
        .mr = 32,
        .attack_speed = 0.697,
        .ms = 340,
        .range = 225,
    },
    .per = .{
        .hp = 101,
        .mp = 35,
        .hp_regen = 0.6,
        .mp_regen = 0.7,
        .ad = 2.0,
        .armor = 4.5,
        .mr = 2.05,
        .as_pct = 0.03,
    },
    .projectile_speed = 0,
    .visual_base = .ash,
    .resource = .mana,
    .skill_order = .{ 0, 2, 1 },
    .build = &.{ .dorans_blade, .berserkers, .infinity_edge, .bloodthirster, .deaths_dance, .botrk },
    .abilities = .{
        .{
            .name = "Formless Blade",
            .desc = "Passive: Crit grants armor penetration and champion-damage healing that overflows into a shield. Active: Whip thrust empowering basic attacks with +125 range, cone splash, and attack speed for 4s.",
            .kind = .special,
            .style = .arc_slash,
            .cd = 4.0,
            .mana = 30,
            .dmg = 5,
            .dmg_per = 10,
            .ad = 1.0,
            .dtype = .physical,
            .range = 600,
            .radius = 75,
            .windup = 0.25,
            .recover = 0.15,
            .buff_dur = q_buff_dur,
        },
        .{
            .name = "Jubilant Veil",
            .desc = "Shrouds Nilah in mist for 2.25s, dodging basic attacks, reducing magic damage taken by 25%, gaining ghosting and move speed, and sharing protection with touched allies.",
            .kind = .special,
            .style = .buff_haste,
            .cd = 26,
            .cd_per = 1.5,
            .mana = 60,
            .range = w_touch_radius,
            .radius = w_touch_radius,
            .windup = 0,
            .recover = 0,
            .buff_dur = w_dur,
            .ms_pct = 0.15,
        },
        .{
            .name = "Slipstream",
            .desc = "Holds up to 2 charges. Dashes through a target unit, dealing physical damage to enemies passed through.",
            .kind = .special,
            .style = .dash_strike,
            .cd = 0.5,
            .mana = 40,
            .dmg = 65,
            .dmg_per = 25,
            .ad = 0.20,
            .dtype = .physical,
            .range = 550,
            .radius = 90,
            .speed = 1400,
            .windup = 0,
            .recover = 0.10,
        },
        .{
            .name = "Apotheosis",
            .desc = "Whirls Nilah's whip for 1s, damaging nearby enemies before pulling them inward, dealing burst damage, and healing Nilah and nearby allies.",
            .kind = .special,
            .style = .ult_control,
            .cd = 110,
            .cd_per = 15,
            .mana = 80,
            .dmg = 60,
            .dmg_per = 60,
            .ad = 0.80,
            .dtype = .physical,
            .range = 450,
            .radius = 450,
            .ticks = 4,
            .interval = r_tick_interval,
            .windup = 0.25,
            .recover = 0.15,
        },
    },
};

fn eRechargeTime(rank: u8, haste: f32) f32 {
    const base: f32 = switch (std.math.clamp(rank, 1, 5)) {
        1 => 26.0,
        2 => 22.5,
        3 => 19.0,
        4 => 15.5,
        else => 12.0,
    };
    return base * 100.0 / (100.0 + haste);
}

fn ensureECharges(g: *const Game, e: Entity, h: *comp.Hero) void {
    if (h.rank[2] == 0) return;
    const haste = if (g.w.get(e, .stats)) |st| st.haste else 0;
    const recharge = eRechargeTime(h.rank[2], haste);
    if (h.kit.dyn.u[u_e_init] == 0) {
        spellbook.initCharges(h, 2, 2, recharge, 2);
        h.kit.dyn.u[u_e_init] = 1;
        h.kit.dyn.u[u_e_rank] = h.rank[2];
    } else if (h.kit.dyn.u[u_e_rank] != h.rank[2]) {
        h.spell.charges[2].recharge = @max(0.1, recharge);
        h.kit.dyn.u[u_e_rank] = h.rank[2];
    }
}

fn nearestAlliedHero(g: *Game, self: Entity, team: u8, center: Vec2, range: f32) Entity {
    if (team >= 2) return .none;
    var best: Entity = .none;
    var best_d: f32 = range;
    for (g.heroes[team]) |ally| {
        if (ally.eql(self) or g.aliveUnit(ally) == null) continue;
        const ap = c.posOf(g, ally);
        const d = ap.dist(center);
        if (d <= best_d) {
            best_d = d;
            best = ally;
        }
    }
    return best;
}

/// Passive Joy Unending: amplifies incoming healing by 15%.
pub fn healAmp(h: *const comp.Hero) f32 {
    _ = h;
    return 1.15;
}

/// Q active grants +125 attack range for 4s.
pub fn extraRange(h: *const comp.Hero) f32 {
    return if (h.kit.dyn.f[f_q_buff] > 0) q_extra_range else 0;
}

/// W Jubilant Veil grants ghosting while active.
pub fn ghost(h: *const comp.Hero) bool {
    return h.kit.dyn.f[f_w_buff] > 0;
}

/// Nilah can weave Q during her E dash.
pub fn canCastDuringDash(h: *const comp.Hero, slot: u8) bool {
    return slot == 0 and h.rank[0] > 0;
}

/// Marks Q-empowered basic attacks as unstoppable windups.
pub fn empoweredAttack(_: *const Game, _: Entity, h: *const comp.Hero) bool {
    return h.kit.dyn.f[f_q_buff] > 0;
}

/// Applies Q passive crit-scaling armor penetration, Q active attack speed, and W active move speed.
pub fn stats(h: *const comp.Hero, s: *data.Stats) void {
    const d = c.dynConst(h);
    if (h.rank[0] > 0) {
        const crit = std.math.clamp(s.crit, 0.0, 1.0);
        s.armor_pen = @min(1.0, s.armor_pen + 0.33 * crit);
    }
    if (d.f[f_q_buff] > 0) {
        const qr: f32 = @floatFromInt(@max(1, d.u[u_q_rank]) - 1);
        s.as_pct += 0.15 + 0.10 * qr;
    }
    if (d.f[f_w_buff] > 0) {
        const wr: f32 = @floatFromInt(@max(1, d.u[u_w_rank]) - 1);
        s.ms *= (1.0 + 0.15 + 0.025 * wr);
    }
}

/// W Jubilant Veil dodges incoming basic attacks from non-structure enemies.
pub fn blocksDamage(g: *const Game, dst: Entity, h: *const comp.Hero, src: Entity) bool {
    if (h.kit.dyn.f[f_w_buff] <= 0 or src.isNone()) return false;
    const su = g.w.get(src, .unit) orelse return false;
    if (!su.alive or su.kind.structure()) return false;

    var saw_basic = false;
    var saw_non_basic = false;
    for (g.damage.items) |ev| {
        if (!ev.src.eql(src) or !ev.dst.eql(dst)) continue;
        if (ev.flags.basic) saw_basic = true else if (!ev.flags.proc) saw_non_basic = true;
    }
    if (saw_basic and !saw_non_basic) return true;
    if (saw_non_basic and !saw_basic) return false;

    if (su.kind != .hero) return true;
    if (g.w.get(src, .attack)) |at| {
        if (at.anim >= 0.99 and at.target.eql(dst)) return true;
    }
    var pq = g.w.query(&.{.proj});
    while (pq.next()) |pr| {
        const p = pr.get(.proj);
        if (p.src.eql(src) and p.target.eql(dst) and p.flags.basic) return true;
    }
    return false;
}

/// W Jubilant Veil reduces incoming magic damage by 25%.
pub fn damageMult(_: *const Game, _: Entity, h: *const comp.Hero, dtype: data.DamageType) f32 {
    if (h.kit.dyn.f[f_w_buff] > 0 and dtype == .magic) return 0.75;
    return 1.0;
}

/// Q active splashes basic attacks in a cone toward the target.
pub fn onBasicAttack(g: *Game, e: Entity, target: Entity) void {
    const h = g.w.get(e, .hero) orelse return;
    if (h.kit.dyn.f[f_q_buff] <= 0) return;
    const pos = c.posOf(g, e);
    const tp = c.posOf(g, target);
    const st = g.w.get(e, .stats) orelse return;
    const angle = tp.sub(pos).angle();
    const reach = st.range + q_extra_range + 65.0;
    const splash_dmg = st.ad * (1.0 + 0.25 * std.math.clamp(st.crit, 0.0, 1.0));
    const hits = effect.queryCone(g, e, c.teamOf(g, e), pos, angle, reach, q_cone_half_angle, .{ .exclude = target });
    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        g.hit(.{
            .src = e,
            .dst = dst,
            .amount = splash_dmg,
            .dtype = .physical,
            .flags = .{ .ability = true, .proc = true },
            .style = .arc_slash,
        });
    }
    g.emit(.{ .area = .{ .p = pos, .dir = angle, .radius = reach, .a = &data.hero(h.kind).abilities[0], .src = e, .variant = 1 } });
}

/// Q passive heals from damage dealt (scaling with crit) and converts overhealing into a shield; R tracks champion damage dealt.
pub fn onDamageDealt(g: *Game, src: Entity, _: Entity, h: *comp.Hero, tu: *const comp.Unit, dealt: f32, flags: comp.DamageFlags) void {
    if (dealt <= 0) return;
    if (h.kit.dyn.f[f_r_t] > 0 and flags.ability and tu.kind == .hero) {
        h.kit.dyn.f[f_r_dmg] += dealt;
    }
    if (h.rank[0] == 0 or (!flags.basic and !flags.ability)) return;
    const hp = g.w.get(src, .health) orelse return;
    const crit = if (g.w.get(src, .stats)) |st| std.math.clamp(st.crit, 0.0, 1.0) else 0;
    const rate: f32 = if (tu.kind == .hero) (0.06 + 0.20 * crit) else (0.02 + 0.08 * crit);
    const raw_heal = dealt * rate;
    if (raw_heal <= 0) return;

    const missing = @max(0.0, hp.max - hp.hp);
    const eff_heal = raw_heal * healAmp(h);
    const healed = effect.healUnit(g, src, src, raw_heal);
    const overflow = @max(0.0, eff_heal - missing);
    if (overflow > 0) {
        effect.shieldUnit(g, src, @min(overflow, hp.max * 0.25), 6.0);
    }

    const ally = nearestAlliedHero(g, src, c.teamOf(g, src), c.posOf(g, src), passive_share_range);
    if (!ally.isNone()) {
        if (healed > 0) _ = effect.healUnit(g, src, ally, raw_heal * 0.25);
        if (overflow > 0) effect.shieldUnit(g, ally, @min(overflow * 0.25, hp.max * 0.15), 6.0);
    }
}

/// Passive Joy Unending: grants bonus XP to Nilah and the nearest allied hero when slaying lane minions.
pub fn onKill(g: *Game, killer: Entity, kh: *comp.Hero, victim: Entity, victim_kind: data.UnitKind) void {
    _ = kh;
    if (victim_kind != .melee and victim_kind != .ranged and victim_kind != .siege) return;
    const vu = g.w.get(victim, .unit) orelse return;
    const ku = g.w.get(killer, .unit) orelse return;
    const ally = nearestAlliedHero(g, killer, ku.team, c.posOf(g, victim), passive_share_range);
    if (ally.isNone()) return;
    const bonus_xp = vu.xp * 0.20;
    if (bonus_xp <= 0) return;
    g.giveXp(killer, bonus_xp);
    g.giveXp(ally, bonus_xp);
}

/// Advances E charges, windup telegraphs, E dash end splash, W ally-touch sharing, and R Apotheosis spinning ticks/pull/heal.
pub fn tick(g: *Game, e: Entity, h: *comp.Hero) void {
    ensureECharges(g, e, h);
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const team = c.teamOf(g, e);

    // Emit Q rect / R ring telegraph once during cast windup.
    if (h.cast.slot == 0) {
        if (d.u[u_cast_tele] != 1) {
            d.u[u_cast_tele] = 1;
            const q_dir = c.dirTo(pos, h.cast.at);
            const q_def = &def.abilities[0];
            g.fx(pos, .{
                .kind = .telegraph_rect,
                .dur = h.cast.t + c.dt,
                .radius = q_def.range,
                .width = q_def.radius,
                .dir = q_dir.angle(),
                .to = pos.add(q_dir.mul(q_def.range)),
                .team = team,
                .color = style.vfx_pal.ice,
            });
        }
    } else if (h.cast.slot == 3) {
        if (d.u[u_cast_tele] != 2) {
            d.u[u_cast_tele] = 2;
            const r_def = &def.abilities[3];
            g.fx(pos, .{
                .kind = .telegraph_ring,
                .dur = h.cast.t + c.dt,
                .radius = r_def.radius,
                .team = team,
                .color = style.vfx_pal.ice,
            });
        }
    } else {
        d.u[u_cast_tele] = 0;
    }

    if (d.f[f_e_dashing] > 0) {
        sweepEDash(g, e, h, pos, team);
        const still_dashing = if (g.w.get(e, .mover)) |m| m.dash_t > 0 else false;
        if (!still_dashing) {
            d.f[f_e_dashing] = 0;
            const start_p = d.pt[pt_e_start];
            const wake_delta = pos.sub(start_p);
            const wake_len = wake_delta.len();
            const wake_dir = if (wake_len > 1.0) wake_delta.angle() else (if (g.w.get(e, .pos)) |ps| ps.face else 0);
            const e_def = &def.abilities[2];
            g.emit(.{ .area = .{ .p = pos, .dir = wake_dir, .radius = e_def.radius, .a = e_def, .src = e, .variant = 1 } });
            if (wake_len > 20.0) {
                g.emit(.{ .area = .{
                    .p = start_p.lerp(pos, 0.5),
                    .dir = wake_dir,
                    .radius = @max(wake_len * 0.5, 60.0),
                    .a = e_def,
                    .src = e,
                    .variant = 2,
                } });
            }
        }
    }

    if (d.f[f_q_buff] > 0) d.f[f_q_buff] = @max(0.0, d.f[f_q_buff] - c.dt);

    if (d.f[f_w_buff] > 0) {
        d.f[f_w_buff] = @max(0.0, d.f[f_w_buff] - c.dt);
        shareWToTouchedAllies(g, e, h);
    }

    if (d.f[f_r_t] > 0) {
        stepApotheosis(g, e, h);
    }
}

fn sweepEDash(g: *Game, e: Entity, h: *comp.Hero, pos: Vec2, team: u8) void {
    const d = c.dyn(h);
    const e_def = &def.abilities[2];
    const prev = d.pt[pt_e_prev];
    const step = pos.sub(prev);
    const step_len = step.len();
    const hits = if (step_len > 0.5)
        effect.queryRect(g, e, team, prev, step.angle(), step_len, e_def.radius, .{})
    else
        effect.queryCircle(g, e, team, pos, e_def.radius, .{});
    for (hits.slice()) |dst| {
        if (c.kits.realmIsolated(g, e, dst)) continue;
        var seen = false;
        for (d.ent) |rec| {
            if (rec.eql(dst)) {
                seen = true;
                break;
            }
        }
        if (seen) continue;
        var stored = false;
        for (&d.ent) |*rec| {
            if (rec.isNone()) {
                rec.* = dst;
                stored = true;
                break;
            }
        }
        if (!stored) {
            // Fallback deduplication when >4 targets are swept: skip if already within prev radius.
            const tu = g.w.get(dst, .unit);
            const r_lim = e_def.radius + (if (tu) |u| u.radius else 0);
            if (c.posOf(g, dst).dist(prev) <= r_lim) continue;
        }
        if (d.f[f_e_dmg] > 0) {
            g.hit(.{ .src = e, .dst = dst, .amount = d.f[f_e_dmg], .dtype = e_def.dtype, .flags = .{ .ability = true }, .style = e_def.style });
        }
    }
    d.pt[pt_e_prev] = pos;
}

fn shareWToTouchedAllies(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    const u = g.w.get(e, .unit) orelse return;
    if (u.team >= 2) return;
    const pos = c.posOf(g, e);
    const wr: f32 = @floatFromInt(@max(1, d.u[u_w_rank]) - 1);
    const ms_pct: f32 = 0.15 + 0.025 * wr;

    for (g.heroes[u.team]) |ally| {
        if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
        const ah = g.w.get(ally, .hero) orelse continue;
        const bit: u8 = @as(u8, 1) << @intCast(ah.slot & 7);
        if ((d.u[u_w_allies] & bit) != 0) continue;
        const au = g.w.get(ally, .unit) orelse continue;
        if (c.posOf(g, ally).dist(pos) > w_touch_radius + u.radius + au.radius) continue;
        d.u[u_w_allies] |= bit;
        if (g.w.get(ally, .buffs)) |ab| {
            ab.add(.{ .kind = .ms, .value = ms_pct, .time = w_ally_dur, .src = e });
            ab.add(.{ .kind = .stats, .stats = .{ .armor = 90, .mr = 40 }, .time = w_ally_dur, .src = e });
        }
        g.fx(c.posOf(g, ally), .{ .kind = .ring, .dur = 0.4, .radius = 90, .color = data.hero(h.kind).color });
    }
}

fn stepApotheosis(g: *Game, e: Entity, h: *comp.Hero) void {
    const d = c.dyn(h);
    d.f[f_r_t] = @max(0.0, d.f[f_r_t] - c.dt);
    d.f[f_r_tick] += c.dt;

    while (d.u[u_r_ticks] < 4 and (d.f[f_r_tick] >= r_tick_interval or d.f[f_r_t] <= 0)) {
        d.f[f_r_tick] -= r_tick_interval;
        d.u[u_r_ticks] += 1;
        const pos = c.posOf(g, e);
        const st = g.w.get(e, .stats) orelse break;
        const r_def = &data.hero(h.kind).abilities[3];
        const rk: f32 = @floatFromInt(@max(1, d.u[u_r_rank]) - 1);

        if (d.u[u_r_ticks] < 4) {
            const tick_dmg = 15.0 + 15.0 * rk + 0.28 * st.ad;
            _ = c.circleHit(g, e, pos, r_def.radius, r_def, tick_dmg, .none, 0, 0, .{});
        } else {
            const burst_dmg = 125.0 + 100.0 * rk + 1.20 * st.ad;
            const targets = effect.queryCircle(g, e, c.teamOf(g, e), pos, r_def.radius, .{});
            const hit_count = c.strikeList(g, e, targets, r_def, burst_dmg, .none, 0, 0);
            for (targets.slice()) |dst| {
                if (c.kits.realmIsolated(g, e, dst)) continue;
                effect.displaceUnit(g, dst, pos, -r_pull_dist);
            }
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = r_def.radius, .a = r_def, .src = e, .push = -r_pull_dist, .variant = 1 } });

            if (hit_count > 0) {
                const base_heal = 70.0 + 45.0 * rk + 0.35 * st.ad + d.f[f_r_dmg] * 0.20;
                _ = effect.healUnit(g, e, e, base_heal);
                const team = c.teamOf(g, e);
                if (team < 2) for (g.heroes[team]) |ally| {
                    if (ally.eql(e) or g.aliveUnit(ally) == null) continue;
                    if (c.posOf(g, ally).dist(pos) <= r_def.radius + 100.0) {
                        _ = effect.healUnit(g, e, ally, base_heal);
                        g.fx(c.posOf(g, ally), .{ .kind = .ring, .dur = 0.45, .radius = 110, .color = style.vfx_pal.aqua });
                    }
                };
            }
            d.f[f_r_t] = 0;
            break;
        }
    }
}

/// Resolves Nilah's Q whip thrust, W veil activation, E dash through unit, and R whirlpool start.
pub fn special(ctx: c.kit_api.CastCtx) void {
    const g = ctx.g;
    const e = ctx.e;
    const h = ctx.h;
    const d = c.dyn(h);
    const pos = c.posOf(g, e);
    const dir = c.dirTo(pos, ctx.cursor);

    switch (ctx.spell.origin_slot) {
        0 => {
            _ = c.rectHit(g, e, pos, dir.angle(), ctx.spell.def.range, ctx.spell.def.radius, ctx.spell.def, ctx.dmg, .none, 0, 0);
            d.f[f_q_buff] = q_buff_dur;
            d.u[u_q_rank] = ctx.spell.rank;
            g.emit(.{ .area = .{
                .p = pos,
                .dir = dir.angle(),
                .radius = ctx.spell.def.range,
                .a = ctx.spell.def,
                .src = e,
                .variant = 0,
            } });
        },
        1 => {
            d.f[f_w_buff] = w_dur;
            d.u[u_w_rank] = ctx.spell.rank;
            d.u[u_w_allies] = 0;
            shareWToTouchedAllies(g, e, h);
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = w_touch_radius, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        2 => {
            ensureECharges(g, e, h);
            var dash_target = ctx.cursor;
            const near = c.nearestEnemy(g, e, ctx.cursor, 220.0);
            if (!near.isNone()) {
                const tp = c.posOf(g, near);
                if (tp.dist(pos) <= ctx.spell.def.range) {
                    const through = c.dirTo(pos, tp);
                    const dest = tp.add(through.mul(160.0));
                    dash_target = pos.add(c.dirTo(pos, dest).mul(@min(ctx.spell.def.range, dest.dist(pos))));
                }
            }
            if (effect.dashUnit(g, e, .{ .cursor = dash_target, .range = ctx.spell.def.range, .speed = ctx.spell.def.speed, .wall_mode = .cross_if_landable })) {
                if (g.w.get(e, .mover)) |m| if (m.dash_t > 0) {
                    const end_p = pos.add(m.dash_vel.mul(m.dash_t));
                    const dash_delta = end_p.sub(pos);
                    const dash_len = dash_delta.len();
                    const dash_ang = if (dash_len > 1.0) dash_delta.angle() else dir.angle();
                    d.f[f_e_dashing] = 1.0;
                    d.f[f_e_dmg] = ctx.dmg;
                    d.pt[pt_e_start] = pos;
                    d.pt[pt_e_prev] = pos;
                    d.ent = @splat(.none);
                    g.emit(.{ .area = .{
                        .p = pos,
                        .dir = dash_ang,
                        .radius = 120.0,
                        .a = ctx.spell.def,
                        .src = e,
                        .variant = 0,
                    } });
                };
            }
        },
        3 => {
            d.f[f_r_t] = r_dur;
            d.f[f_r_tick] = 0;
            d.f[f_r_dmg] = 0;
            d.u[u_r_rank] = ctx.spell.rank;
            d.u[u_r_ticks] = 0;
            g.emit(.{ .area = .{ .p = pos, .dir = 0, .radius = ctx.spell.def.radius, .a = ctx.spell.def, .src = e, .variant = 0 } });
        },
        else => {},
    }
}

test "nilah Q range+cone, W dodge+magic reduction, E 2 charges, and R pull+heal" {
    if (comptime !@hasField(data.HeroKind, "nilah")) return;
    const kind: data.HeroKind = @field(data.HeroKind, "nilah");
    const g = try c.testDuel(kind);
    defer g.destroy();

    const p = g.player;
    const foe = g.heroes[1][0];
    while (g.w.get(foe, .hero).?.level < 18) g.giveXp(foe, 1000);
    g.tick();

    const spot: Vec2 = .{ .x = 6400, .y = 7000 };
    const foe_spot: Vec2 = .{ .x = 6700, .y = 7000 };
    g.teleport(p, spot);
    g.teleport(foe, foe_spot);

    // E has 2 charges initialized.
    try std.testing.expectEqual(@as(u8, 2), g.w.get(p, .hero).?.spell.charges[2].charges);

    // Q emits telegraph_rect during windup, increases range by +125, and deals thrust damage.
    const foe_hp0 = g.w.get(foe, .health).?.hp;
    g.command(p, .{ .cast = .{ .slot = 0, .at = foe_spot } });
    c.runSim(g, 0.05);
    var saw_q_tele = false;
    var fq = g.w.query(&.{.fx});
    while (fq.next()) |fr| if (fr.get(.fx).kind == .telegraph_rect) {
        saw_q_tele = true;
    };
    try std.testing.expect(saw_q_tele);
    c.runSim(g, 0.30);
    try std.testing.expect(g.w.get(foe, .health).?.hp < foe_hp0);
    try std.testing.expectEqual(@as(f32, 125.0), extraRange(g.w.get(p, .hero).?));

    // W blocks basic attacks and reduces magic damage by 25%.
    g.command(p, .{ .cast = .{ .slot = 1, .at = spot } });
    c.runSim(g, 0.1);
    const p_hp0 = g.w.get(p, .health).?.hp;
    g.hit(.{ .src = foe, .dst = p, .amount = 100, .dtype = .physical, .flags = .{ .basic = true } });
    g.tick();
    try std.testing.expectEqual(p_hp0, g.w.get(p, .health).?.hp);
    try std.testing.expectEqual(@as(f32, 0.75), damageMult(g, p, g.w.get(p, .hero).?, .magic));

    // E consumes 1 charge and dashes cleanly.
    g.command(p, .{ .cast = .{ .slot = 2, .at = foe_spot } });
    c.runSim(g, 0.5);
    try std.testing.expectEqual(@as(u8, 1), g.w.get(p, .hero).?.spell.charges[2].charges);
    try std.testing.expectEqual(@as(f32, 0.0), g.w.get(p, .hero).?.kit.dyn.f[f_e_dashing]);

    // R emits telegraph_ring during windup, pulls enemy inward, and heals Nilah.
    g.w.get(p, .health).?.hp = 400;
    g.teleport(p, spot);
    g.teleport(foe, .{ .x = 6750, .y = 7000 });
    g.command(p, .{ .cast = .{ .slot = 3, .at = spot } });
    c.runSim(g, 0.05);
    var saw_r_tele = false;
    var fr_q = g.w.query(&.{.fx});
    while (fr_q.next()) |fr| if (fr.get(.fx).kind == .telegraph_ring) {
        saw_r_tele = true;
    };
    try std.testing.expect(saw_r_tele);
    c.runSim(g, 1.35);
    try std.testing.expect(g.w.get(p, .health).?.hp > 400);
    try std.testing.expect(c.posOf(g, foe).dist(spot) < 350.0);
}
